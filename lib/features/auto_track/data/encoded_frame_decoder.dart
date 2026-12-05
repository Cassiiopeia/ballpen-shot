import 'dart:typed_data';
import 'dart:ui' as ui;

import '../domain/analysis_trace.dart';
import '../domain/gray_frame.dart';
import 'decoded_frame_fitter.dart';

/// 인코딩된 프레임(JPEG) 풀기: 엔진 그림 디코더 > 요청 크기 RGBA, RGBA > 회색
abstract final class EncodedFrameDecoder {
  // 밝기 환산 가중치 (합 256): 빨강, 초록, 파랑
  static const int redLumaWeight = 77;
  static const int greenLumaWeight = 150;
  static const int blueLumaWeight = 29;
  static const int rgbaBytesPerPixel = DecodedFrameFitter.rgbaBytesPerPixel;

  /// 인코딩된 그림 > 요청 크기 회색 화소
  static Future<GrayFrame> decodeGrayFrame(
    Uint8List encodedFrame, {
    required int width,
    required int height,
    required double timeSeconds,
  }) async => toGrayFrame(
    await decodeRgba(encodedFrame, width: width, height: height),
    timeSeconds,
  );

  /// RGBA > 회색 화소
  static GrayFrame toGrayFrame(RgbaImage image, double timeSeconds) {
    final Uint8List rgba = image.pixels;
    final Uint8List pixels = Uint8List(image.width * image.height);
    for (int pixelIndex = 0; pixelIndex < pixels.length; pixelIndex++) {
      final int byteIndex = pixelIndex * rgbaBytesPerPixel;
      pixels[pixelIndex] =
          (redLumaWeight * rgba[byteIndex] +
              greenLumaWeight * rgba[byteIndex + 1] +
              blueLumaWeight * rgba[byteIndex + 2]) >>
          8;
    }
    return GrayFrame(
      width: image.width,
      height: image.height,
      pixels: pixels,
      timeSeconds: timeSeconds,
    );
  }

  /// 인코딩된 그림 > 요청 크기 RGBA 화소 (엔진의 그림 디코더 > 크기 맞춤, 디코드 시간은 분석 계측에 남김)
  static Future<RgbaImage> decodeRgba(
    Uint8List encodedFrame, {
    required int width,
    required int height,
  }) async => DecodedFrameFitter.fitRgba(
    await AnalysisTrace.timeWork(
      'frameDecode',
      () => _decodeRgba(encodedFrame),
    ),
    width,
    height,
  );

  static Future<RgbaImage> _decodeRgba(Uint8List encodedFrame) async {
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
}
