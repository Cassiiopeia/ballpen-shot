import 'dart:math' as math;
import 'dart:typed_data';

/// 풀린 그림: 크기와 RGBA 화소
typedef RgbaImage = ({int width, int height, Uint8List pixels});

/// 풀린 프레임 > 요청 크기 (모자란 칸·줄은 가장자리 화소 복제, 넘친 칸·줄은 잘라냄)
/// pro_video_editor 축소(contain)가 소수점을 버려 요청보다 1픽셀 작게 나오는 해상도 대응 (예: 1280x2276 > 1079x1920, #194)
abstract final class DecodedFrameFitter {
  static const int rgbaBytesPerPixel = 4;
  // 맞춰 주는 크기 차 상한 (픽셀): 소수점 버림 오차만 받고 그 이상은 좌표가 어긋나므로 실패
  static const int maximumSizeGapPixels = 2;

  /// RGBA 그림 > 요청 크기 RGBA (크기가 같으면 그대로)
  static RgbaImage fitRgba(RgbaImage image, int width, int height) {
    if (image.width == width && image.height == height) return image;
    return (
      width: width,
      height: height,
      pixels: fitPixels(
        pixels: image.pixels,
        sourceWidth: image.width,
        sourceHeight: image.height,
        bytesPerPixel: rgbaBytesPerPixel,
        width: width,
        height: height,
      ),
    );
  }

  /// 화소 평면(줄 우선, 화소당 bytesPerPixel 바이트) > 요청 크기 평면
  static Uint8List fitPixels({
    required Uint8List pixels,
    required int sourceWidth,
    required int sourceHeight,
    required int bytesPerPixel,
    required int width,
    required int height,
  }) {
    if (sourceWidth == width && sourceHeight == height) return pixels;
    if ((sourceWidth - width).abs() > maximumSizeGapPixels ||
        (sourceHeight - height).abs() > maximumSizeGapPixels) {
      throw StateError(
        'decoded frame ${sourceWidth}x$sourceHeight != requested ${width}x$height',
      );
    }
    final Uint8List fitted = Uint8List(width * height * bytesPerPixel);
    final int copiedRowBytes = math.min(width, sourceWidth) * bytesPerPixel;
    final int lastPixelOffset = (sourceWidth - 1) * bytesPerPixel;
    for (int row = 0; row < height; row++) {
      // 넘친 줄은 버리고 모자란 줄은 마지막 줄 복제
      final int sourceRowStart =
          math.min(row, sourceHeight - 1) * sourceWidth * bytesPerPixel;
      final int rowStart = row * width * bytesPerPixel;
      fitted.setRange(
        rowStart,
        rowStart + copiedRowBytes,
        pixels,
        sourceRowStart,
      );
      // 모자란 칸은 그 줄 마지막 화소 복제
      for (
        int offset = copiedRowBytes;
        offset < width * bytesPerPixel;
        offset += bytesPerPixel
      ) {
        fitted.setRange(
          rowStart + offset,
          rowStart + offset + bytesPerPixel,
          pixels,
          sourceRowStart + lastPixelOffset,
        );
      }
    }
    return fitted;
  }
}
