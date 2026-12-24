import 'dart:typed_data';

/// dart:ffi 가 없는 플랫폼: C 코드 없음 (align_kernels_native.dart 와 같은 모양)
abstract final class AlignKernels {
  static bool isEnabled = false;

  static bool get isUsable => false;

  static int warp(
    Uint8List from,
    int sourceWidth,
    int sourceHeight,
    Float64List matrix,
    int left,
    int top,
    int width,
    int height,
    Uint8List pixels,
    Uint8List outside,
  ) => throw UnsupportedError('align kernels');

  static double cost(
    Uint8List fromPixels,
    Uint8List toPixels,
    int width,
    int left,
    int right,
    int top,
    int bottom,
    int shiftX,
    int shiftY,
    int stride,
    double stopAtOrAbove,
  ) => throw UnsupportedError('align kernels');

  static double costExcluded(
    Uint8List fromPixels,
    Uint8List toPixels,
    Uint8List fromMask,
    Uint8List toMask,
    int width,
    int left,
    int right,
    int top,
    int bottom,
    int shiftX,
    int shiftY,
    int stride,
  ) => throw UnsupportedError('align kernels');

  static void shrink(
    Uint8List from,
    int sourceWidth,
    int width,
    int height,
    int factor,
    Uint8List pixels,
  ) => throw UnsupportedError('align kernels');

  static int halve(
    Uint8List finerPixels,
    Uint8List finerMask,
    int finerWidth,
    int width,
    int height,
    Uint8List pixels,
    Uint8List mask,
  ) => throw UnsupportedError('align kernels');

  static void refine(
    Uint8List from,
    Uint8List to,
    Uint8List fromMask,
    Uint8List toMask,
    int width,
    int height,
    int shiftX,
    int shiftY,
    int stride,
    Float64List shift,
  ) => throw UnsupportedError('align kernels');

  static void stackPlane(
    Uint8List rgb,
    int sourceWidth,
    int sourceHeight,
    int left,
    int top,
    int width,
    int height,
    Float32List stacked,
  ) => throw UnsupportedError('align kernels');

  static bool warpBox(
    Uint8List rgb,
    int sourceWidth,
    int sourceHeight,
    double planeLeft,
    double planeTop,
    Float64List matrix,
    int boxLeft,
    int boxTop,
    int width,
    int height,
    Uint8List warped,
  ) => throw UnsupportedError('align kernels');

  static bool trackLevel({
    required Float32List fromPixels,
    required Float32List gradientX,
    required Float32List gradientY,
    required int fromWidth,
    required int fromHeight,
    required Float32List toPixels,
    required int toWidth,
    required int toHeight,
    required Float64List start,
    required Float64List next,
    required Uint8List tracked,
  }) => throw UnsupportedError('align kernels');
}
