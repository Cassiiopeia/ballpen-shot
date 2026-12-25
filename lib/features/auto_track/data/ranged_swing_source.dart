import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'dart:math' as math;

import '../domain/gray_frame.dart';
import '../domain/impact_sound_finder.dart';
import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';
import 'swing_resource_releaser.dart';
import 'swing_video_file_source.dart';

/// 영상의 한 구간만 있는 것처럼 읽는 소스: 프레임 번호·시각·소리를 구간 시작 기준으로 바꿈 (#738)
/// 분석 단계는 그대로, 구간 밖 프레임은 읽지 않음 (분석 결과 시각은 startOffset 을 더해 원본 기준으로)
class RangedSwingSource implements SwingVideoFileSource, SwingResourceReleaser {
  RangedSwingSource({
    required this.inner,
    required this.start,
    required this.end,
  });

  /// 구간이 없거나 파일 소스가 아니면 null (원본 그대로 분석)
  static RangedSwingSource? wrapOrNull(
    SwingFrameSource frameSource,
    AnalysisRange? range,
  ) {
    if (range == null || frameSource is! SwingVideoFileSource) return null;
    return RangedSwingSource(
      inner: frameSource,
      start: range.start,
      end: range.end,
    );
  }

  final SwingVideoFileSource inner;
  final Duration start;
  final Duration end;

  // 원본 영상 정보와 구간 첫 프레임 번호 (readVideoInfo 에서 정함)
  SwingVideoInfo? _originalInfo;
  int _firstFrame = 0;
  bool _isToVideoEnd = false;

  /// 구간 첫 프레임의 원본 영상 시각 (프레임 경계에 맞춤)
  Duration get startOffset => Duration(
    microseconds: (_offsetSeconds * Duration.microsecondsPerSecond).round(),
  );

  double get _offsetSeconds {
    final SwingVideoInfo? originalInfo = _originalInfo;
    return originalInfo == null
        ? 0
        : _firstFrame / originalInfo.framesPerSecond;
  }

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final SwingVideoInfo originalInfo = await inner.readVideoInfo();
    _originalInfo = originalInfo;
    final double framesPerSecond = originalInfo.framesPerSecond;
    final int totalFrameCount = originalInfo.totalFrameCount;
    double secondsOf(Duration time) =>
        time.inMicroseconds / Duration.microsecondsPerSecond;
    _firstFrame = (secondsOf(start) * framesPerSecond).floor().clamp(
      0,
      math.max(0, totalFrameCount - 1),
    );
    final int endFrame = (secondsOf(end) * framesPerSecond).ceil().clamp(
      _firstFrame,
      totalFrameCount,
    );
    // 끝까지면 원본 길이에서 그대로 빼고(전체 구간은 원본과 같은 값), 중간 끝은 반 프레임 여유로 마지막 프레임 유지
    _isToVideoEnd = endFrame >= totalFrameCount;
    return SwingVideoInfo(
      framesPerSecond: framesPerSecond,
      durationSeconds: _isToVideoEnd
          ? originalInfo.durationSeconds - _offsetSeconds
          : (endFrame - _firstFrame + 0.5) / framesPerSecond,
      // 소리도 같은 만큼 잘라 소리·영상 어긋남은 그대로
      videoStartSeconds: originalInfo.videoStartSeconds,
      analysisWidth: originalInfo.analysisWidth,
      analysisHeight: originalInfo.analysisHeight,
    );
  }

  /// 원본 영상 정보에 요청한 분석 크기 (카메라 움직임처럼 단계마다 다른 크기로 읽음)
  SwingVideoInfo _toOriginalInfo(SwingVideoInfo requested) {
    final SwingVideoInfo originalInfo = _originalInfo!;
    return SwingVideoInfo(
      framesPerSecond: originalInfo.framesPerSecond,
      durationSeconds: originalInfo.durationSeconds,
      videoStartSeconds: originalInfo.videoStartSeconds,
      analysisWidth: requested.analysisWidth,
      analysisHeight: requested.analysisHeight,
    );
  }

  List<int> _toOriginalFrames(List<int> frameIndices) => <int>[
    for (final int frameIndex in frameIndices) frameIndex + _firstFrame,
  ];

  GrayFrame _toRangeFrame(GrayFrame frame) => GrayFrame(
    width: frame.width,
    height: frame.height,
    pixels: frame.pixels,
    timeSeconds: frame.timeSeconds - _offsetSeconds,
  );

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async => (await inner.readGrayFrames(
    _toOriginalFrames(frameIndices),
    _toOriginalInfo(videoInfo),
  )).map(_toRangeFrame).toList();

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async => (await inner.readSceneFrames(
    _toOriginalFrames(frameIndices),
    _toOriginalInfo(videoInfo),
  )).map(_toRangeFrame).toList();

  @override
  Future<SourceSize> readSourceSize() => inner.readSourceSize();

  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) async => <RegionFrame>[
    for (final RegionFrame frame in await inner.readRegionFrames(
      _toOriginalFrames(frameIndices),
      _toOriginalInfo(videoInfo),
      region,
    ))
      RegionFrame(
        brightness: _toRangeFrame(frame.brightness),
        blue: _toRangeFrame(frame.blue),
      ),
  ];

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => inner.readColorRegionFrames(
    _toOriginalFrames(frameIndices),
    _toOriginalInfo(videoInfo),
    region,
  );

  /// 구간의 소리만: 0초가 구간 시작이 되게 앞을 자름 (영상 끝까지면 뒤는 그대로)
  @override
  Future<AudioSamples?> readAudioSamples() async {
    final AudioSamples? audio = await inner.readAudioSamples();
    if (audio == null) return null;
    final SwingVideoInfo originalInfo =
        _originalInfo ?? await inner.readVideoInfo();
    int toSample(double soundSeconds) => (soundSeconds * audio.sampleRate)
        .round()
        .clamp(0, audio.samples.length);
    final int firstSample = toSample(_offsetSeconds);
    final int lastSample = _isToVideoEnd
        ? audio.samples.length
        : toSample(
            originalInfo.videoStartSeconds +
                end.inMicroseconds / Duration.microsecondsPerSecond,
          );
    return AudioSamples(
      samples: audio.samples.sublist(firstSample, lastSample),
      sampleRate: audio.sampleRate,
    );
  }

  @override
  void planGrayFrames(List<int> frameIndices, SwingVideoInfo videoInfo) =>
      inner.planGrayFrames(
        _toOriginalFrames(frameIndices),
        _toOriginalInfo(videoInfo),
      );

  @override
  void planSourceFrames(List<int> frameIndices) =>
      inner.planSourceFrames(_toOriginalFrames(frameIndices));

  @override
  Future<void> releaseAnalysisResources() async {
    final Object source = inner;
    if (source is SwingResourceReleaser) {
      await source.releaseAnalysisResources();
    }
  }
}
