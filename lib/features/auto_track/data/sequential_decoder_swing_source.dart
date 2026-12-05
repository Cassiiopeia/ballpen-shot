import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

import '../domain/analysis_trace.dart';
import '../domain/gray_frame.dart';
import '../domain/impact_sound_finder.dart';
import '../domain/memory_budget_tier.dart';
import '../domain/memory_budget_tier_table.dart';
import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';
import 'native_sequential_frame_reader.dart';
import 'region_plane_converter.dart';
import 'sequential_frame_pixel_store.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';
import 'swing_resource_releaser.dart';
import 'swing_video_file_source.dart';

/// 프레임 읽기를 네이티브 순차 디코더로 (#197): 정보·오디오·크기는 썸네일 소스 그대로, 프레임만 원시 화소로
/// 네이티브 디코더 실패 (#218): 새 세션으로 같은 요청 1회 재시도 > 또 실패면 앞 화면일 때만 그 영상 끝까지 썸네일 대체
/// 앱이 뒤에 있으면 돌아올 때까지만 썸네일 경로, 돌아온 뒤 다음 요청에서 디코더 재생성 (대체·재생성은 분석 로그·계측에 남김)
class SequentialDecoderSwingSource
    implements SwingVideoFileSource, SwingResourceReleaser {
  SequentialDecoderSwingSource({
    required this.thumbnailSource,
    required NativeSequentialFrameReader frameReader,
    bool Function() isAppInForeground = _isAppLifecycleResumed,
    MemoryBudgetTierSettings Function() readMemoryBudgetSettings =
        _readUnmanagedSettings,
  }) : _pixelStore = SequentialFramePixelStore(frameReader),
       _isAppInForeground = isAppInForeground,
       _readMemoryBudgetSettings = readMemoryBudgetSettings;

  // 계측 이름: 대체 횟수, 디코더 재생성 횟수 (analysis_work_metrics.dart 와 같은 값)
  static const String fallbackCounterName = 'sequentialDecoderFallback';
  static const String recreateCounterName = 'sequentialDecoderRecreate';
  static const String _logTag = 'frame reader';

  final SwingVideoFileSource thumbnailSource;
  final SequentialFramePixelStore _pixelStore;
  final bool Function() _isAppInForeground;
  // 묶음·캐시·세션 상한 = 메모리 예산 등급 값 (#223, 요청마다 다시 읽음)
  final MemoryBudgetTierSettings Function() _readMemoryBudgetSettings;
  bool _isSequentialDecoderDisabled = false;
  // 앱이 뒤에 있는 동안 디코더가 실패해 썸네일 경로로 읽는 중 (앞 화면 복귀 후 다음 요청에서 해제)
  bool _isPausedWhileInBackground = false;

  bool get isSequentialDecoderDisabled => _isSequentialDecoderDisabled;

  bool get isPausedWhileInBackground => _isPausedWhileInBackground;

  // 예고·읽기를 썸네일 경로로 보낼지 (영구 대체 또는 백그라운드 일시 정지)
  bool get _isThumbnailPathActive =>
      _isSequentialDecoderDisabled || _isPausedWhileInBackground;

  @override
  Future<SwingVideoInfo> readVideoInfo() => thumbnailSource.readVideoInfo();

  /// 분석 끝: 화소 캐시 비움 > 네이티브 디코더 세션 닫기 > 썸네일 경로 캐시 비움 (#223, 30초 쉼 닫기를 기다리지 않음)
  @override
  Future<void> releaseAnalysisResources() async {
    _pixelStore.clear();
    await _pixelStore.frameReader.releaseVideo();
    final Object thumbnail = thumbnailSource;
    if (thumbnail is SwingResourceReleaser) {
      await thumbnail.releaseAnalysisResources();
    }
  }

  @override
  Future<SourceSize> readSourceSize() => thumbnailSource.readSourceSize();

  @override
  Future<AudioSamples?> readAudioSamples() =>
      thumbnailSource.readAudioSamples();

  @override
  void planGrayFrames(List<int> frameIndices, SwingVideoInfo videoInfo) {
    if (_isThumbnailPathActive) {
      thumbnailSource.planGrayFrames(frameIndices, videoInfo);
      return;
    }
    _pixelStore.plan(_grayRequestOf(videoInfo), frameIndices);
  }

  // 원본 크기 읽기는 영역을 읽을 때 정해져 예고를 묶지 않음 (순차 디코더는 앞으로만 디코드해 묶음 효과 작음)
  @override
  void planSourceFrames(List<int> frameIndices) {
    if (_isThumbnailPathActive) {
      thumbnailSource.planSourceFrames(frameIndices);
    }
  }

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => _readWithFallback(
    readSequential: () async => _convertFrames(
      await _pixelStore.read(
        _grayRequestOf(videoInfo),
        frameIndices,
        videoInfo,
      ),
      frameIndices,
      (Uint8List pixels, SequentialFrameShape shape, int frameIndex) =>
          _toGrayFrame(pixels, shape, frameIndex, videoInfo),
    ),
    readThumbnail: () =>
        thumbnailSource.readGrayFrames(frameIndices, videoInfo),
  );

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => _readWithFallback(
    readSequential: () async => _convertFrames(
      await _readSourceFrames(
        frameIndices,
        videoInfo,
        NativeFramePixelFormat.gray,
        null,
      ),
      frameIndices,
      (Uint8List pixels, SequentialFrameShape shape, int frameIndex) =>
          _toGrayFrame(pixels, shape, frameIndex, videoInfo),
    ),
    readThumbnail: () =>
        thumbnailSource.readSceneFrames(frameIndices, videoInfo),
  );

  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => _readWithFallback(
    readSequential: () async => _convertFrames(
      await _readSourceFrames(
        frameIndices,
        videoInfo,
        NativeFramePixelFormat.rgb,
        region,
      ),
      frameIndices,
      // 자른 영역이면 (0,0) 부터, 아니면 전체 화면에서 영역 자르기 (기존과 같은 범위 오류)
      (Uint8List pixels, SequentialFrameShape shape, int frameIndex) =>
          RegionPlaneConverter.cut(
            pixels: pixels,
            imageWidth: shape.isCropped ? region.width : shape.width,
            bytesPerPixel: NativeFramePixelFormat.rgb.bytesPerPixel,
            region: shape.isCropped ? _originRegionOf(region) : region,
            timeSeconds: frameIndex / videoInfo.framesPerSecond,
          ),
    ),
    readThumbnail: () =>
        thumbnailSource.readRegionFrames(frameIndices, videoInfo, region),
  );

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => _readWithFallback(
    readSequential: () async => _convertFrames(
      await _readSourceFrames(
        frameIndices,
        videoInfo,
        NativeFramePixelFormat.rgb,
        region,
      ),
      frameIndices,
      (Uint8List pixels, SequentialFrameShape shape, int _) => shape.isCropped
          ? RgbPlane(
              width: region.width,
              height: region.height,
              rgb: pixels,
              left: region.left,
              top: region.top,
            )
          : RegionPlaneConverter.cutColor(
              pixels: pixels,
              imageWidth: shape.width,
              bytesPerPixel: NativeFramePixelFormat.rgb.bytesPerPixel,
              region: region,
            ),
    ),
    readThumbnail: () =>
        thumbnailSource.readColorRegionFrames(frameIndices, videoInfo, region),
  );

  /// 순차 디코더로 읽기: 네이티브 실패면 1회 재시도 > 또 실패면 대체 또는 백그라운드 일시 정지 (변환 오류는 그대로 전달)
  Future<T> _readWithFallback<T>({
    required Future<T> Function() readSequential,
    required Future<T> Function() readThumbnail,
  }) async {
    if (_isSequentialDecoderDisabled) return readThumbnail();
    if (_isPausedWhileInBackground) {
      if (!_isAppInForeground()) return readThumbnail();
      _resumeAfterBackground();
    }
    try {
      return await readSequential();
    } on SequentialFrameReadException catch (error) {
      if (!error.isNativeDecoderFailure) {
        _disableSequentialDecoder(error);
        return readThumbnail();
      }
    }
    // 재시도 (실패한 네이티브 세션은 채널이 버려 이번 요청에서 새로 만듦: ios·android VideoFrameReaderChannel)
    _noteDecoderRecreate();
    try {
      return await readSequential();
    } on SequentialFrameReadException catch (retryError) {
      if (retryError.isNativeDecoderFailure && !_isAppInForeground()) {
        _pauseWhileInBackground(retryError);
      } else {
        _disableSequentialDecoder(retryError);
      }
      return readThumbnail();
    }
  }

  /// 원본 크기(readSourceSize) 프레임 화소 (영역이 있으면 네이티브에서 잘라 받음)
  Future<({SequentialFrameShape shape, List<Uint8List> pixels})>
  _readSourceFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    NativeFramePixelFormat pixelFormat,
    PixelRegion? region,
  ) async {
    final SourceSize size = await readSourceSize();
    final MemoryBudgetTierSettings budget = _readMemoryBudgetSettings();
    final String regionKey = region == null
        ? 'full'
        : '${region.left},${region.top},${region.width}x${region.height}';
    return _pixelStore.read(
      (
        cacheKey: '${pixelFormat.name}:${size.width}x${size.height}:$regionKey',
        outputWidth: size.width,
        outputHeight: size.height,
        pixelFormat: pixelFormat,
        cropRegion: region,
        batchFrames: budget.sequentialSourceBatchFrames,
        storedBytes: budget.sequentialSourceCacheBytes,
        maximumDecoderSessionCount: budget.maximumDecoderSessionCount,
      ),
      frameIndices,
      videoInfo,
    );
  }

  /// 분석 크기 회색 요청 모양
  SequentialFrameRequest _grayRequestOf(SwingVideoInfo videoInfo) {
    final MemoryBudgetTierSettings budget = _readMemoryBudgetSettings();
    return (
      cacheKey: 'gray:${videoInfo.analysisWidth}x${videoInfo.analysisHeight}',
      outputWidth: videoInfo.analysisWidth,
      outputHeight: videoInfo.analysisHeight,
      pixelFormat: NativeFramePixelFormat.gray,
      cropRegion: null,
      batchFrames: budget.sequentialScaledBatchFrames,
      storedBytes: budget.sequentialScaledCacheBytes,
      maximumDecoderSessionCount: budget.maximumDecoderSessionCount,
    );
  }

  List<T> _convertFrames<T>(
    ({SequentialFrameShape shape, List<Uint8List> pixels}) frames,
    List<int> frameIndices,
    T Function(Uint8List pixels, SequentialFrameShape shape, int frameIndex)
    convert,
  ) => <T>[
    for (final (int position, Uint8List pixels) in frames.pixels.indexed)
      convert(pixels, frames.shape, frameIndices[position]),
  ];

  GrayFrame _toGrayFrame(
    Uint8List pixels,
    SequentialFrameShape shape,
    int frameIndex,
    SwingVideoInfo videoInfo,
  ) => GrayFrame(
    width: shape.width,
    height: shape.height,
    pixels: pixels,
    timeSeconds: frameIndex / videoInfo.framesPerSecond,
  );

  PixelRegion _originRegionOf(PixelRegion region) =>
      PixelRegion(left: 0, top: 0, width: region.width, height: region.height);

  /// 예산 관리 없이 만든 소스 (시험): 고정값
  static MemoryBudgetTierSettings _readUnmanagedSettings() =>
      MemoryBudgetTierTable.unmanagedSettings;

  /// 앱 생명주기 > 앞 화면 여부 (상태 모름은 앞 화면으로 봄, inactive·hidden·paused 는 뒤)
  static bool _isAppLifecycleResumed() {
    final AppLifecycleState? lifecycleState =
        SchedulerBinding.instance.lifecycleState;
    return lifecycleState == null ||
        lifecycleState == AppLifecycleState.resumed;
  }

  void _noteDecoderRecreate() {
    AppLogger.info(_logTag, 'sequential decoder failed > recreate and retry');
    AnalysisTrace.counted(recreateCounterName);
  }

  /// 백그라운드 일시 정지: 보관 화소는 그대로 (같은 프레임 = 같은 화소), 돌아온 뒤 다음 요청에서 재생성
  void _pauseWhileInBackground(SequentialFrameReadException error) {
    if (_isPausedWhileInBackground) return;
    _isPausedWhileInBackground = true;
    final String reason = LogValueSanitizer.sanitize(error.reason);
    AppLogger.warning(
      _logTag,
      'sequential decoder failed in background > thumbnail path until foreground : $reason',
    );
    AnalysisTrace.noted('frame reader : background pause : $reason');
  }

  void _resumeAfterBackground() {
    _isPausedWhileInBackground = false;
    AppLogger.info(_logTag, 'app in foreground > sequential decoder resumed');
    AnalysisTrace.noted('frame reader : sequential decoder resumed');
  }

  /// 대체 전환 1회: 분석 로그·계측에 사유를 남기고 보관 화소·네이티브 세션 정리
  void _disableSequentialDecoder(SequentialFrameReadException error) {
    if (_isSequentialDecoderDisabled) return;
    _isSequentialDecoderDisabled = true;
    final String reason = LogValueSanitizer.sanitize(error.reason);
    AppLogger.warning(
      _logTag,
      'sequential decoder failed > thumbnail path : $reason',
    );
    AnalysisTrace.counted(fallbackCounterName);
    AnalysisTrace.noted('frame reader : thumbnail fallback : $reason');
    _pixelStore.clear();
    unawaited(_pixelStore.frameReader.releaseVideo());
  }
}
