import 'dart:typed_data';

import 'gray_frame.dart';

/// 광류 피라미드 한 층: 밝기와 샤르 기울기 (기울기는 밝기 1단위 기준)
class OpticalFlowLevel {
  OpticalFlowLevel(this.width, this.height, this.pixels)
    : gradientX = Float32List(width * height),
      gradientY = Float32List(width * height) {
    _fillScharrGradients();
  }

  final int width;
  final int height;
  final Float32List pixels;
  final Float32List gradientX;
  final Float32List gradientY;

  // 샤르 3x3 가중치 합 (3+10+3)x2: 기울기를 밝기 1단위로 되돌리는 값
  static const double _scharrNormalizer = 32;

  /// 창 왼쪽 위 (x, y) 부터 한 변 side 의 쌍선형 밝기 > window (행 우선, 범위 밖은 가장자리 반사)
  void fillBrightnessWindow(double x, double y, int side, Float32List window) =>
      _fillWindow(pixels, x, y, side, window, true);

  /// 같은 창의 쌍선형 기울기 (범위 밖은 0)
  void fillGradientWindows(
    double x,
    double y,
    int side,
    Float32List windowX,
    Float32List windowY,
  ) {
    _fillWindow(gradientX, x, y, side, windowX, false);
    _fillWindow(gradientY, x, y, side, windowY, false);
  }

  /// 창 안 화소는 소수 위치가 같아 가중치 4개를 한 번만 계산 (창 전체가 안쪽이면 범위 확인 생략)
  void _fillWindow(
    Float32List plane,
    double x,
    double y,
    int side,
    Float32List window,
    bool isReflected,
  ) {
    final int left = x.floor(), top = y.floor();
    final double partX = x - left, partY = y - top;
    final double topLeft = (1 - partX) * (1 - partY);
    final double topRight = partX * (1 - partY);
    final double bottomLeft = (1 - partX) * partY;
    final double bottomRight = partX * partY;
    final bool isInside =
        left >= 0 && top >= 0 && left + side < width && top + side < height;
    for (int row = 0; row < side; row++) {
      for (int column = 0; column < side; column++) {
        final int sourceColumn = left + column, sourceRow = top + row;
        if (isInside) {
          final int index = sourceRow * width + sourceColumn;
          window[row * side + column] =
              plane[index] * topLeft +
              plane[index + 1] * topRight +
              plane[index + width] * bottomLeft +
              plane[index + width + 1] * bottomRight;
        } else {
          window[row * side + column] =
              _at(plane, sourceColumn, sourceRow, isReflected) * topLeft +
              _at(plane, sourceColumn + 1, sourceRow, isReflected) * topRight +
              _at(plane, sourceColumn, sourceRow + 1, isReflected) *
                  bottomLeft +
              _at(plane, sourceColumn + 1, sourceRow + 1, isReflected) *
                  bottomRight;
        }
      }
    }
  }

  double _at(Float32List plane, int column, int row, bool isReflected) {
    if (column < 0 || row < 0 || column >= width || row >= height) {
      if (!isReflected) return 0;
      column = _reflect(column, width);
      row = _reflect(row, height);
    }
    return plane[row * width + column];
  }

  void _fillScharrGradients() {
    for (int row = 0; row < height; row++) {
      final int up = _reflect(row - 1, height) * width;
      final int middle = row * width;
      final int down = _reflect(row + 1, height) * width;
      for (int column = 0; column < width; column++) {
        final int left = _reflect(column - 1, width);
        final int right = _reflect(column + 1, width);
        final Float32List p = pixels;
        gradientX[middle + column] =
            (3 * (p[up + right] - p[up + left]) +
                10 * (p[middle + right] - p[middle + left]) +
                3 * (p[down + right] - p[down + left])) /
            _scharrNormalizer;
        gradientY[middle + column] =
            (3 * (p[down + left] - p[up + left]) +
                10 * (p[down + column] - p[up + column]) +
                3 * (p[down + right] - p[up + right])) /
            _scharrNormalizer;
      }
    }
  }

  static int _reflect(int position, int size) {
    if (size == 1) return 0;
    while (position < 0 || position >= size) {
      position = position < 0 ? -position : 2 * size - position - 2;
    }
    return position;
  }
}

/// 광류 피라미드: 원본 > 반씩 줄인 층 (가우시안 5x5 축소, OpenCV pyrDown 과 같은 크기·가중치)
class OpticalFlowPyramid {
  OpticalFlowPyramid._(this.levels);

  factory OpticalFlowPyramid.build(GrayFrame frame, int maximumLevel) {
    final List<OpticalFlowLevel> levels = <OpticalFlowLevel>[
      OpticalFlowLevel(
        frame.width,
        frame.height,
        Float32List.fromList(<double>[
          for (final int v in frame.pixels) v.toDouble(),
        ]),
      ),
    ];
    while (levels.length <= maximumLevel) {
      final OpticalFlowLevel previous = levels.last;
      levels.add(_halve(previous));
    }
    return OpticalFlowPyramid._(levels);
  }

  final List<OpticalFlowLevel> levels;

  // pyrDown 가중치 (1 4 6 4 1) / 16
  static const List<double> _kernel = <double>[1, 4, 6, 4, 1];

  /// 5x5 가우시안 흐림 후 짝수 화소만 (가장자리 반사, 결과는 밝기 정수로 반올림)
  static OpticalFlowLevel _halve(OpticalFlowLevel source) {
    final int width = (source.width + 1) ~/ 2;
    final int height = (source.height + 1) ~/ 2;
    final Float32List rows = Float32List(width * source.height);
    for (int row = 0; row < source.height; row++) {
      for (int column = 0; column < width; column++) {
        double total = 0;
        for (int tap = -2; tap <= 2; tap++) {
          total +=
              _kernel[tap + 2] *
              source.pixels[row * source.width +
                  OpticalFlowLevel._reflect(column * 2 + tap, source.width)];
        }
        rows[row * width + column] = total;
      }
    }
    final Float32List pixels = Float32List(width * height);
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        double total = 0;
        for (int tap = -2; tap <= 2; tap++) {
          total +=
              _kernel[tap + 2] *
              rows[OpticalFlowLevel._reflect(row * 2 + tap, source.height) *
                      width +
                  column];
        }
        pixels[row * width + column] = (total / 256).roundToDouble();
      }
    }
    return OpticalFlowLevel(width, height, pixels);
  }
}
