import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import '../domain/foot_roi_settings.dart';
import '../domain/gray_frame.dart';
import '../domain/impact_sound_finder.dart';
import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';
import 'decoded_frame_fitter.dart';
import 'encoded_frame_cache.dart';
import 'encoded_frame_decoder.dart';
import 'region_plane_converter.dart';
import 'swing_audio_source.dart';
import 'swing_color_region_source.dart';
import 'swing_frame_read_planner.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';
import 'swing_scene_source.dart';
import 'wav_audio_parser.dart';

/// pro_video_editor로 영상 파일 읽기: 정보, 지정 프레임(JPEG > 회색), 원본 해상도 영역(회색·컬러)·전체 화면, 오디오(WAV > 모노)
/// 인코딩 프레임은 크기별 캐시로 묶어 읽고 다시 쓰며(#166), 한 요청의 프레임은 동시에 디코드
class ProVideoEditorSwingSource
    implements
        SwingFrameSource,
        SwingAudioSource,
        SwingColorRegionSource,
        SwingSceneSource,
        SwingFrameReadPlanner {
  ProVideoEditorSwingSource(String videoPath)
    : _video = EditorVideo.file(videoPath);

  // 메타데이터에 fps가 없을 때 쓰는 값
  static const double fallbackFramesPerSecond = 30;
  // 분석 프레임 JPEG 품질 (0..100): 작은 공의 밝기 차 보존
  static const int analysisJpegQuality = 90;
  // 원본 해상도 프레임 JPEG 품질 (0..100)
  static const int sourceJpegQuality = 95;
  // 원본 해상도 한 번에 RGBA 로 푸는 프레임 수 (메모리 상한)
  static const int sourceChunkFrames = 4;
  // 네이티브 호출 한 번에 묶는 프레임 수: 원본 해상도, 분석·보정 해상도 (요청 시간 제한 30초 안)
  static const int sourceBatchFrames = 12;
  static const int scaledBatchFrames = 30;
  // 캐시 보관 상한 (인코딩 바이트): 원본 해상도, 분석·보정 크기별
  static const int sourceCacheBytes = 48 * 1024 * 1024;
  static const int scaledCacheBytes = 24 * 1024 * 1024;

  final EditorVideo _video;
  // 원본 해상도 JPEG (영역·컬러 영역·장면 공용, 같은 크기·품질)
  final EncodedFrameCache _sourceFrameCache = EncodedFrameCache(
    maximumBatchFrames: sourceBatchFrames,
    maximumStoredBytes: sourceCacheBytes,
  );
  // 분석 너비 > 그 크기 JPEG
  final Map<int, EncodedFrameCache> _scaledFrameCacheByWidth =
      <int, EncodedFrameCache>{};
  Future<VideoMetadata>? _metadata;

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final VideoMetadata metadata = await _readMetadata();
    final double? frameRate = metadata.frameRate;
    final ui.Size analysisSize = _fitLongSide(
      metadata.resolution,
      SwingFrameSource.analysisLongSidePixels,
    );
    return SwingVideoInfo(
      framesPerSecond: frameRate != null && frameRate > 0
          ? frameRate
          : fallbackFramesPerSecond,
      durationSeconds:
          metadata.duration.inMicroseconds / Duration.microsecondsPerSecond,
      analysisWidth: analysisSize.width.round(),
      analysisHeight: analysisSize.height.round(),
    );
  }

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final List<Uint8List> encodedFrames = await _scaledCacheOf(videoInfo).read(
      frameIndices,
      (List<int> batch) => _readEncodedFrames(
        _toTimestamps(batch, videoInfo),
        ui.Size(
          videoInfo.analysisWidth.toDouble(),
          videoInfo.analysisHeight.toDouble(),
        ),
        analysisJpegQuality,
      ),
    );
    return Future.wait(<Future<GrayFrame>>[
      for (final (int position, Uint8List encodedFrame)
          in encodedFrames.indexed)
        EncodedFrameDecoder.decodeGrayFrame(
          encodedFrame,
          width: videoInfo.analysisWidth,
          height: videoInfo.analysisHeight,
          timeSeconds: frameIndices[position] / videoInfo.framesPerSecond,
        ),
    ]);
  }

  @override
  void planGrayFrames(List<int> frameIndices, SwingVideoInfo videoInfo) =>
      _scaledCacheOf(videoInfo).plan(frameIndices);

  @override
  void planSourceFrames(List<int> frameIndices) =>
      _sourceFrameCache.plan(frameIndices);

  @override
  Future<SourceSize> readSourceSize() async {
    final ui.Size resolution = (await _readMetadata()).resolution;
    final ui.Size size = _fitLongSide(
      resolution,
      math.min(
        resolution.longestSide.round(),
        FootRoiSettings.maximumSourceLongSidePixels,
      ),
    );
    return (width: size.width.round(), height: size.height.round());
  }

  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => _readSourceFrames(
    frameIndices,
    videoInfo,
    // 영역만 남기고 전체 화면은 버림
    (RgbaImage image, int frameIndex) => RegionPlaneConverter.cut(
      pixels: image.pixels,
      imageWidth: image.width,
      bytesPerPixel: EncodedFrameDecoder.rgbaBytesPerPixel,
      region: region,
      timeSeconds: frameIndex / videoInfo.framesPerSecond,
    ),
  );

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => _readSourceFrames(
    frameIndices,
    videoInfo,
    // 영역 RGB만 남기고 전체 화면은 버림
    (RgbaImage image, int _) => RegionPlaneConverter.cutColor(
      pixels: image.pixels,
      imageWidth: image.width,
      bytesPerPixel: EncodedFrameDecoder.rgbaBytesPerPixel,
      region: region,
    ),
  );

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => _readSourceFrames(
    frameIndices,
    videoInfo,
    (RgbaImage image, int frameIndex) => EncodedFrameDecoder.toGrayFrame(
      image,
      frameIndex / videoInfo.framesPerSecond,
    ),
  );

  /// 원본 해상도 프레임 > 변환 결과 (캐시로 묶어 읽기, 묶음 단위로 동시에 풀어 요청 크기로 맞춰 바꾼 뒤 전체 화면은 버림)
  Future<List<T>> _readSourceFrames<T>(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    T Function(RgbaImage image, int frameIndex) convert,
  ) async {
    final SourceSize size = await readSourceSize();
    final List<T> frames = <T>[];
    for (
      int start = 0;
      start < frameIndices.length;
      start += sourceChunkFrames
    ) {
      final List<int> chunk = frameIndices.sublist(
        start,
        math.min(start + sourceChunkFrames, frameIndices.length),
      );
      final List<Uint8List> encodedFrames = await _sourceFrameCache.read(
        chunk,
        (List<int> batch) => _readEncodedFrames(
          _toTimestamps(batch, videoInfo),
          ui.Size(size.width.toDouble(), size.height.toDouble()),
          sourceJpegQuality,
        ),
      );
      frames.addAll(
        await Future.wait(<Future<T>>[
          for (final (int position, Uint8List encodedFrame)
              in encodedFrames.indexed)
            EncodedFrameDecoder.decodeRgba(
              encodedFrame,
              width: size.width,
              height: size.height,
            ).then((RgbaImage image) => convert(image, chunk[position])),
        ]),
      );
    }
    return frames;
  }

  /// 분석 크기 JPEG 캐시 (너비별)
  EncodedFrameCache _scaledCacheOf(SwingVideoInfo videoInfo) =>
      _scaledFrameCacheByWidth[videoInfo.analysisWidth] ??= EncodedFrameCache(
        maximumBatchFrames: scaledBatchFrames,
        maximumStoredBytes: scaledCacheBytes,
      );

  /// 영상 메타데이터 (한 번만 읽음, 실패하면 다음 호출에 다시 읽음)
  Future<VideoMetadata> _readMetadata() {
    final Future<VideoMetadata> pending = _metadata ??= ProVideoEditor.instance
        .getMetadata(_video);
    return pending.catchError((Object error) {
      _metadata = null;
      throw error;
    });
  }

  /// 프레임 번호 > 프레임 표시 구간의 가운데 시각 (반올림으로 옆 프레임이 잡히지 않게)
  List<Duration> _toTimestamps(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => <Duration>[
    for (final int frameIndex in frameIndices)
      Duration(
        microseconds:
            ((frameIndex + 0.5) /
                    videoInfo.framesPerSecond *
                    Duration.microsecondsPerSecond)
                .round(),
      ),
  ];

  /// 시각 목록 > 인코딩된 프레임 (요청 수와 같아야 함)
  /// 플러그인은 못 읽은 프레임을 빼고 돌려줘 번호가 한 칸씩 밀리므로, 개수가 다르면 절반씩 나눠 다시 읽음
  Future<List<Uint8List>> _readEncodedFrames(
    List<Duration> timestamps,
    ui.Size outputSize,
    int jpegQuality,
  ) async {
    final List<Uint8List> encodedFrames = await ProVideoEditor.instance
        .getThumbnails(
          ThumbnailConfigs(
            video: _video,
            outputSize: outputSize,
            outputFormat: ThumbnailFormat.jpeg,
            jpegQuality: jpegQuality,
            boxFit: ThumbnailBoxFit.contain,
            timestamps: timestamps,
          ),
        );
    if (encodedFrames.length == timestamps.length) return encodedFrames;
    if (timestamps.length <= 1) {
      throw StateError('frame read failed at ${timestamps.first}');
    }
    final int halfCount = timestamps.length ~/ 2;
    return <Uint8List>[
      ...await _readEncodedFrames(
        timestamps.sublist(0, halfCount),
        outputSize,
        jpegQuality,
      ),
      ...await _readEncodedFrames(
        timestamps.sublist(halfCount),
        outputSize,
        jpegQuality,
      ),
    ];
  }

  @override
  Future<AudioSamples?> readAudioSamples() async {
    try {
      if (!await ProVideoEditor.instance.hasAudioTrack(_video)) return null;
      final Uint8List wavBytes = await ProVideoEditor.instance.extractAudio(
        AudioExtractConfigs(video: _video, format: AudioFormat.wav),
      );
      return WavAudioParser.parse(wavBytes);
    } catch (_) {
      // 오디오를 못 읽으면 무음 영상처럼 영상 근거만으로 분석
      return null;
    }
  }

  /// 긴 변을 지정 크기에 맞춘 크기 (비율 유지, 짝수 픽셀)
  ui.Size _fitLongSide(ui.Size resolution, int longSidePixels) {
    final double scale = longSidePixels / resolution.longestSide;
    int toEvenPixels(double length) => (length * scale / 2).round() * 2;
    return ui.Size(
      toEvenPixels(resolution.width).toDouble(),
      toEvenPixels(resolution.height).toDouble(),
    );
  }
}
