import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import '../domain/foot_roi_settings.dart';
import '../domain/gray_frame.dart';
import '../domain/impact_sound_finder.dart';
import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';
import 'region_plane_converter.dart';
import 'swing_audio_source.dart';
import 'swing_color_region_source.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';
import 'swing_scene_source.dart';
import 'wav_audio_parser.dart';

/// pro_video_editor로 영상 파일 읽기: 정보, 지정 프레임(JPEG > 회색), 원본 해상도 영역(회색·컬러)·전체 화면, 오디오(WAV > 모노)
class ProVideoEditorSwingSource
    implements
        SwingFrameSource,
        SwingAudioSource,
        SwingColorRegionSource,
        SwingSceneSource {
  ProVideoEditorSwingSource(String videoPath)
    : _video = EditorVideo.file(videoPath);

  // 메타데이터에 fps가 없을 때 쓰는 값
  static const double fallbackFramesPerSecond = 30;
  // 분석 프레임 JPEG 품질 (0..100): 작은 공의 밝기 차 보존
  static const int analysisJpegQuality = 90;
  // 밝기 환산 가중치 (합 256): 빨강, 초록, 파랑
  static const int redLumaWeight = 77;
  static const int greenLumaWeight = 150;
  static const int blueLumaWeight = 29;
  static const int rgbaBytesPerPixel = 4;
  // 원본 해상도 프레임 JPEG 품질 (0..100)
  static const int sourceJpegQuality = 95;
  // 원본 해상도 한 번에 받는 프레임 수 (메모리 상한)
  static const int sourceChunkFrames = 4;

  final EditorVideo _video;

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
      _video,
    );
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
    final List<Uint8List> encodedFrames = await _readEncodedFrames(
      _toTimestamps(frameIndices, videoInfo),
      ui.Size(
        videoInfo.analysisWidth.toDouble(),
        videoInfo.analysisHeight.toDouble(),
      ),
      analysisJpegQuality,
    );
    return <GrayFrame>[
      for (final (int position, Uint8List encodedFrame)
          in encodedFrames.indexed)
        await _decodeGrayFrame(
          encodedFrame,
          frameIndices[position] / videoInfo.framesPerSecond,
        ),
    ];
  }

  @override
  Future<SourceSize> readSourceSize() async {
    final ui.Size resolution = (await ProVideoEditor.instance.getMetadata(
      _video,
    )).resolution;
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
  ) async {
    final SourceSize size = await readSourceSize();
    final List<RegionFrame> frames = <RegionFrame>[];
    for (
      int start = 0;
      start < frameIndices.length;
      start += sourceChunkFrames
    ) {
      final List<int> chunk = frameIndices.sublist(
        start,
        math.min(start + sourceChunkFrames, frameIndices.length),
      );
      final List<Uint8List> encodedFrames = await _readEncodedFrames(
        _toTimestamps(chunk, videoInfo),
        ui.Size(size.width.toDouble(), size.height.toDouble()),
        sourceJpegQuality,
      );
      // 한 장씩 풀어 영역만 남기고 전체 화면은 버림
      for (final (int position, Uint8List encodedFrame)
          in encodedFrames.indexed) {
        final _RgbaImage image = await _decodeRgba(encodedFrame);
        frames.add(
          RegionPlaneConverter.cut(
            pixels: image.pixels,
            imageWidth: image.width,
            bytesPerPixel: rgbaBytesPerPixel,
            region: region,
            timeSeconds: chunk[position] / videoInfo.framesPerSecond,
          ),
        );
      }
    }
    return frames;
  }

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) async {
    final SourceSize size = await readSourceSize();
    final List<RgbPlane> frames = <RgbPlane>[];
    for (
      int start = 0;
      start < frameIndices.length;
      start += sourceChunkFrames
    ) {
      final List<int> chunk = frameIndices.sublist(
        start,
        math.min(start + sourceChunkFrames, frameIndices.length),
      );
      final List<Uint8List> encodedFrames = await _readEncodedFrames(
        _toTimestamps(chunk, videoInfo),
        ui.Size(size.width.toDouble(), size.height.toDouble()),
        sourceJpegQuality,
      );
      // 한 장씩 풀어 영역 RGB만 남기고 전체 화면은 버림
      for (final Uint8List encodedFrame in encodedFrames) {
        final _RgbaImage image = await _decodeRgba(encodedFrame);
        frames.add(
          RegionPlaneConverter.cutColor(
            pixels: image.pixels,
            imageWidth: image.width,
            bytesPerPixel: rgbaBytesPerPixel,
            region: region,
          ),
        );
      }
    }
    return frames;
  }

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final SourceSize size = await readSourceSize();
    final List<GrayFrame> frames = <GrayFrame>[];
    for (
      int start = 0;
      start < frameIndices.length;
      start += sourceChunkFrames
    ) {
      final List<int> chunk = frameIndices.sublist(
        start,
        math.min(start + sourceChunkFrames, frameIndices.length),
      );
      final List<Uint8List> encodedFrames = await _readEncodedFrames(
        _toTimestamps(chunk, videoInfo),
        ui.Size(size.width.toDouble(), size.height.toDouble()),
        sourceJpegQuality,
      );
      for (final (int position, Uint8List encodedFrame)
          in encodedFrames.indexed) {
        frames.add(
          await _decodeGrayFrame(
            encodedFrame,
            chunk[position] / videoInfo.framesPerSecond,
          ),
        );
      }
    }
    return frames;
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

  /// 인코딩된 그림 > 회색 화소 (엔진의 그림 디코더 사용)
  Future<GrayFrame> _decodeGrayFrame(
    Uint8List encodedFrame,
    double timeSeconds,
  ) async {
    final _RgbaImage image = await _decodeRgba(encodedFrame);
    final int width = image.width;
    final int height = image.height;
    final Uint8List rgba = image.pixels;
    final Uint8List pixels = Uint8List(width * height);
    for (int pixelIndex = 0; pixelIndex < pixels.length; pixelIndex++) {
      final int byteIndex = pixelIndex * rgbaBytesPerPixel;
      pixels[pixelIndex] =
          (redLumaWeight * rgba[byteIndex] +
              greenLumaWeight * rgba[byteIndex + 1] +
              blueLumaWeight * rgba[byteIndex + 2]) >>
          8;
    }
    return GrayFrame(
      width: width,
      height: height,
      pixels: pixels,
      timeSeconds: timeSeconds,
    );
  }

  /// 인코딩된 그림 > RGBA 화소
  Future<_RgbaImage> _decodeRgba(Uint8List encodedFrame) async {
    final ui.Codec codec = await ui.instantiateImageCodec(encodedFrame);
    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ui.Image image = frameInfo.image;
    final ByteData? rgbaData = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    final int width = image.width;
    final int height = image.height;
    image.dispose();
    codec.dispose();
    return (
      width: width,
      height: height,
      pixels: rgbaData!.buffer.asUint8List(),
    );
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

typedef _RgbaImage = ({int width, int height, Uint8List pixels});
