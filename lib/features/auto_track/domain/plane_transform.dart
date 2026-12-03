import 'dart:math' as math;

/// 평면 변환 3x3 (행 우선): 기준 프레임 좌표 > 대상 프레임 좌표. 이동·확대·회전·원근
class PlaneTransform {
  const PlaneTransform(this.matrix);

  factory PlaneTransform.translation(double x, double y) =>
      PlaneTransform(<double>[1, 0, x, 0, 1, y, 0, 0, 1]);

  /// (centerX, centerY)를 고정한 확대
  factory PlaneTransform.zoomAbout(
    double zoom,
    double centerX,
    double centerY,
  ) => PlaneTransform(<double>[
    zoom,
    0,
    centerX * (1 - zoom),
    0,
    zoom,
    centerY * (1 - zoom),
    0,
    0,
    1,
  ]);

  static const PlaneTransform identity = PlaneTransform(<double>[
    1,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    1,
  ]);

  final List<double> matrix;

  ({double x, double y}) apply(double x, double y) {
    final double w = matrix[6] * x + matrix[7] * y + matrix[8];
    return (
      x: (matrix[0] * x + matrix[1] * y + matrix[2]) / w,
      y: (matrix[3] * x + matrix[4] * y + matrix[5]) / w,
    );
  }

  /// this(other(점))
  PlaneTransform after(PlaneTransform other) => PlaneTransform(<double>[
    for (int row = 0; row < 3; row++)
      for (int column = 0; column < 3; column++)
        matrix[row * 3] * other.matrix[column] +
            matrix[row * 3 + 1] * other.matrix[3 + column] +
            matrix[row * 3 + 2] * other.matrix[6 + column],
  ]);

  PlaneTransform get inverted {
    final List<double> m = matrix;
    final double a = m[4] * m[8] - m[5] * m[7];
    final double b = m[5] * m[6] - m[3] * m[8];
    final double c = m[3] * m[7] - m[4] * m[6];
    final double determinant = m[0] * a + m[1] * b + m[2] * c;
    return PlaneTransform(<double>[
      a / determinant,
      (m[2] * m[7] - m[1] * m[8]) / determinant,
      (m[1] * m[5] - m[2] * m[4]) / determinant,
      b / determinant,
      (m[0] * m[8] - m[2] * m[6]) / determinant,
      (m[2] * m[3] - m[0] * m[5]) / determinant,
      c / determinant,
      (m[1] * m[6] - m[0] * m[7]) / determinant,
      (m[0] * m[4] - m[1] * m[3]) / determinant,
    ]);
  }

  /// 화면 좌표를 축소 배율만큼 줄인 좌표계의 같은 변환
  PlaneTransform scaledDown(int factor) => PlaneTransform(<double>[
    matrix[0],
    matrix[1],
    matrix[2] / factor,
    matrix[3],
    matrix[4],
    matrix[5] / factor,
    matrix[6] * factor,
    matrix[7] * factor,
    matrix[8],
  ]);

  /// 평균 확대 배율 (줌 판정)
  double get scale =>
      math.sqrt((matrix[0] * matrix[4] - matrix[1] * matrix[3]).abs());
}
