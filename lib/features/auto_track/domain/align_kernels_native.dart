import 'dart:ffi';
import 'dart:typed_data';

@Native<
  Int32 Function(
    Pointer<Uint8>,
    Int32,
    Int32,
    Pointer<Double>,
    Int32,
    Int32,
    Int32,
    Int32,
    Pointer<Uint8>,
    Pointer<Uint8>,
  )
>(symbol: 'bs_warp', isLeaf: true)
external int _warp(
  Pointer<Uint8> from,
  int sourceWidth,
  int sourceHeight,
  Pointer<Double> matrix,
  int left,
  int top,
  int width,
  int height,
  Pointer<Uint8> pixels,
  Pointer<Uint8> outside,
);

@Native<
  Double Function(
    Pointer<Uint8>,
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Double,
  )
>(symbol: 'bs_cost', isLeaf: true)
external double _cost(
  Pointer<Uint8> fromPixels,
  Pointer<Uint8> toPixels,
  int width,
  int left,
  int right,
  int top,
  int bottom,
  int shiftX,
  int shiftY,
  int stride,
  double stopAtOrAbove,
);

@Native<
  Double Function(
    Pointer<Uint8>,
    Pointer<Uint8>,
    Pointer<Uint8>,
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
  )
>(symbol: 'bs_cost_excluded', isLeaf: true)
external double _costExcluded(
  Pointer<Uint8> fromPixels,
  Pointer<Uint8> toPixels,
  Pointer<Uint8> fromMask,
  Pointer<Uint8> toMask,
  int width,
  int left,
  int right,
  int top,
  int bottom,
  int shiftX,
  int shiftY,
  int stride,
);

@Native<
  Void Function(Pointer<Uint8>, Int32, Int32, Int32, Int32, Pointer<Uint8>)
>(symbol: 'bs_shrink', isLeaf: true)
external void _shrink(
  Pointer<Uint8> from,
  int sourceWidth,
  int width,
  int height,
  int factor,
  Pointer<Uint8> pixels,
);

@Native<
  Int32 Function(
    Pointer<Uint8>,
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Pointer<Uint8>,
    Pointer<Uint8>,
  )
>(symbol: 'bs_halve', isLeaf: true)
external int _halve(
  Pointer<Uint8> finerPixels,
  Pointer<Uint8> finerMask,
  int finerWidth,
  int width,
  int height,
  Pointer<Uint8> pixels,
  Pointer<Uint8> mask,
);

@Native<
  Void Function(
    Pointer<Uint8>,
    Pointer<Uint8>,
    Pointer<Uint8>,
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Pointer<Double>,
  )
>(symbol: 'bs_refine', isLeaf: true)
external void _refine(
  Pointer<Uint8> from,
  Pointer<Uint8> to,
  Pointer<Uint8> fromMask,
  Pointer<Uint8> toMask,
  int width,
  int height,
  int shiftX,
  int shiftY,
  int stride,
  Pointer<Double> shift,
);

@Native<
  Void Function(
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Pointer<Float>,
  )
>(symbol: 'bs_stack_plane', isLeaf: true)
external void _stackPlane(
  Pointer<Uint8> rgb,
  int sourceWidth,
  int sourceHeight,
  int left,
  int top,
  int width,
  int height,
  Pointer<Float> stacked,
);

@Native<
  Int32 Function(
    Pointer<Uint8>,
    Int32,
    Int32,
    Double,
    Double,
    Pointer<Double>,
    Int32,
    Int32,
    Int32,
    Int32,
    Pointer<Uint8>,
  )
>(symbol: 'bs_warp_box', isLeaf: true)
external int _warpBox(
  Pointer<Uint8> rgb,
  int sourceWidth,
  int sourceHeight,
  double planeLeft,
  double planeTop,
  Pointer<Double> matrix,
  int boxLeft,
  int boxTop,
  int width,
  int height,
  Pointer<Uint8> warped,
);

@Native<
  Int32 Function(
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Int32,
    Int32,
    Pointer<Float>,
    Int32,
    Int32,
    Pointer<Double>,
    Pointer<Double>,
    Pointer<Uint8>,
    Int32,
  )
>(symbol: 'bs_lk_level', isLeaf: true)
external int _trackLevel(
  Pointer<Float> fromPixels,
  Pointer<Float> gradientX,
  Pointer<Float> gradientY,
  int fromWidth,
  int fromHeight,
  Pointer<Float> toPixels,
  int toWidth,
  int toHeight,
  Pointer<Double> start,
  Pointer<Double> next,
  Pointer<Uint8> tracked,
  int count,
);

/// native/align_kernels.c 호출 (버퍼는 복사 없이 넘김), 라이브러리가 없으면 Dart 계산
abstract final class AlignKernels {
  /// false 면 Dart 계산 (시험에서 두 결과 비교)
  static bool isEnabled = true;

  // 라이브러리 확인은 isolate 마다 처음 1회: 빈 영역 호출
  static final bool _isLoaded = _canLoad();

  static bool get isUsable => isEnabled && _isLoaded;

  static bool _canLoad() {
    try {
      final Uint8List empty = Uint8List(1);
      _cost(empty.address, empty.address, 1, 0, 0, 0, 0, 0, 0, 1, 0);
      return true;
    } on ArgumentError {
      return false;
    }
  }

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
  ) => _warp(
    from.address,
    sourceWidth,
    sourceHeight,
    matrix.address,
    left,
    top,
    width,
    height,
    pixels.address,
    outside.address,
  );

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
  ) => _cost(
    fromPixels.address,
    toPixels.address,
    width,
    left,
    right,
    top,
    bottom,
    shiftX,
    shiftY,
    stride,
    stopAtOrAbove,
  );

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
  ) => _costExcluded(
    fromPixels.address,
    toPixels.address,
    fromMask.address,
    toMask.address,
    width,
    left,
    right,
    top,
    bottom,
    shiftX,
    shiftY,
    stride,
  );

  static void shrink(
    Uint8List from,
    int sourceWidth,
    int width,
    int height,
    int factor,
    Uint8List pixels,
  ) =>
      _shrink(from.address, sourceWidth, width, height, factor, pixels.address);

  static int halve(
    Uint8List finerPixels,
    Uint8List finerMask,
    int finerWidth,
    int width,
    int height,
    Uint8List pixels,
    Uint8List mask,
  ) => _halve(
    finerPixels.address,
    finerMask.address,
    finerWidth,
    width,
    height,
    pixels.address,
    mask.address,
  );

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
  ) => _refine(
    from.address,
    to.address,
    fromMask.address,
    toMask.address,
    width,
    height,
    shiftX,
    shiftY,
    stride,
    shift.address,
  );

  /// stacked: 채널 평면 3개(각 width x height)를 담는 0 으로 채운 뷰
  static void stackPlane(
    Uint8List rgb,
    int sourceWidth,
    int sourceHeight,
    int left,
    int top,
    int width,
    int height,
    Float32List stacked,
  ) => _stackPlane(
    rgb.address,
    sourceWidth,
    sourceHeight,
    left,
    top,
    width,
    height,
    stacked.address,
  );

  /// 성공 true, 좌표가 수가 아니면 false (호출부가 Dart 로 다시 계산해 같은 예외를 냄)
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
  ) =>
      _warpBox(
        rgb.address,
        sourceWidth,
        sourceHeight,
        planeLeft,
        planeTop,
        matrix.address,
        boxLeft,
        boxTop,
        width,
        height,
        warped.address,
      ) ==
      0;

  /// 루카스-카나데 한 층: next 를 보정값으로 덮음, 좌표가 수가 아니면 false (호출부가 Dart 로)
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
  }) =>
      _trackLevel(
        fromPixels.address,
        gradientX.address,
        gradientY.address,
        fromWidth,
        fromHeight,
        toPixels.address,
        toWidth,
        toHeight,
        start.address,
        next.address,
        tracked.address,
        tracked.length,
      ) ==
      0;
}
