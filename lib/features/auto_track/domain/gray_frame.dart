import 'dart:typed_data';

/// 회색 프레임: 영상 한 장의 밝기(0..255, 행 우선)와 표시 시각
class GrayFrame {
  const GrayFrame({
    required this.width,
    required this.height,
    required this.pixels,
    required this.timeSeconds,
  });

  final int width;
  final int height;
  final Uint8List pixels;
  final double timeSeconds;

  /// 같은 크기·시각에 화소만 바꾼 프레임 (흔들림 보정 결과)
  GrayFrame withPixels(Uint8List replacedPixels) => GrayFrame(
    width: width,
    height: height,
    pixels: replacedPixels,
    timeSeconds: timeSeconds,
  );
}
