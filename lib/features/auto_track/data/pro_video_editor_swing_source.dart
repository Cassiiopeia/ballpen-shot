import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import '../domain/gray_frame.dart';
import '../domain/impact_sound_finder.dart';
import 'swing_audio_source.dart';
import 'swing_frame_source.dart';
import 'wav_audio_parser.dart';

/// pro_video_editor로 영상 파일 읽기: 정보, 지정 프레임(JPEG > 회색), 장면 그림, 오디오(WAV > 모노)
class ProVideoEditorSwingSource implements SwingFrameSource, SwingAudioSource {
  ProVideoEditorSwingSource(String videoPath)
    : _video = EditorVideo.file(videoPath);

  // 메타데이터에 fps가 없을 때 쓰는 값
  static const double fallbackFramesPerSecond = 30;
  // 분석 프레임 JPEG 품질 (0..100): 작은 공의 밝기 차 보존
  static const int analysisJpegQuality = 90;
  // 후보 장면 그림 긴 변 (픽셀)과 JPEG 품질
  static const int previewLongSidePixels = 240;
  static const int previewJpegQuality = 80;
  // 밝기 환산 가중치 (합 256): 빨강, 초록, 파랑
  static const int redLumaWeight = 77;
  static const int greenLumaWeight = 150;
  static const int blueLumaWeight = 29;
  static const int rgbaBytesPerPixel = 4;

  final EditorVideo _video;
  ui.Size? _videoResolution;

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
      _video,
    );
    _videoResolution = metadata.resolution;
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
    final List<Uint8List> encodedFrames = await ProVideoEditor.instance
        .getThumbnails(
          ThumbnailConfigs(
            video: _video,
            outputSize: ui.Size(
              videoInfo.analysisWidth.toDouble(),
              videoInfo.analysisHeight.toDouble(),
            ),
            outputFormat: ThumbnailFormat.jpeg,
            jpegQuality: analysisJpegQuality,
            boxFit: ThumbnailBoxFit.contain,
            timestamps: <Duration>[
              for (final int frameIndex in frameIndices)
                // 프레임 표시 구간의 가운데 시각 (반올림으로 옆 프레임이 잡히지 않게)
                Duration(
                  microseconds:
                      ((frameIndex + 0.5) /
                              videoInfo.framesPerSecond *
                              Duration.microsecondsPerSecond)
                          .round(),
                ),
            ],
          ),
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
  Future<Uint8List?> readPreviewImage(double timeSeconds) async {
    try {
      final ui.Size resolution =
          _videoResolution ??
          (await ProVideoEditor.instance.getMetadata(_video)).resolution;
      final List<Uint8List> images = await ProVideoEditor.instance
          .getThumbnails(
            ThumbnailConfigs(
              video: _video,
              outputSize: _fitLongSide(resolution, previewLongSidePixels),
              outputFormat: ThumbnailFormat.jpeg,
              jpegQuality: previewJpegQuality,
              boxFit: ThumbnailBoxFit.contain,
              timestamps: <Duration>[
                Duration(
                  microseconds: (timeSeconds * Duration.microsecondsPerSecond)
                      .round(),
                ),
              ],
            ),
          );
      return images.isEmpty ? null : images.first;
    } catch (_) {
      return null;
    }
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
    final Uint8List rgba = rgbaData!.buffer.asUint8List();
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
