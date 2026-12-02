/// 가중 최소제곱 다항식 피팅 (값 하나, 매개변수 하나): 직선과 2차식
abstract final class WeightedPolynomialFit {
  // 특이 행렬로 보는 피벗 크기
  static const double _singularPivot = 1e-10;

  /// coordinates ~ c0 + c1 * u + c2 * u^2 의 [c0, c1, c2], 특이하면 null
  static List<double>? fitQuadratic(
    List<double> coordinates,
    List<double> parameters,
    List<double> weights,
  ) {
    final List<double> moments = List<double>.filled(5, 0);
    final List<double> sums = List<double>.filled(3, 0);
    for (int index = 0; index < coordinates.length; index++) {
      double power = 1;
      for (int degree = 0; degree < 5; degree++) {
        moments[degree] += weights[index] * power;
        if (degree < 3) {
          sums[degree] += weights[index] * power * coordinates[index];
        }
        power *= parameters[index];
      }
    }
    return _solve3x3(<List<double>>[
      <double>[moments[0], moments[1], moments[2]],
      <double>[moments[1], moments[2], moments[3]],
      <double>[moments[2], moments[3], moments[4]],
    ], sums);
  }

  /// coordinates ~ c0 + c1 * u 의 [c0, c1], 매개변수가 모두 같으면 null
  static List<double>? fitLine(
    List<double> coordinates,
    List<double> parameters,
    List<double> weights,
  ) {
    double weightSum = 0;
    double parameterSum = 0;
    double parameterSquareSum = 0;
    double valueSum = 0;
    double crossSum = 0;
    for (int index = 0; index < coordinates.length; index++) {
      final double weight = weights[index];
      weightSum += weight;
      parameterSum += weight * parameters[index];
      parameterSquareSum += weight * parameters[index] * parameters[index];
      valueSum += weight * coordinates[index];
      crossSum += weight * parameters[index] * coordinates[index];
    }
    final double determinant =
        weightSum * parameterSquareSum - parameterSum * parameterSum;
    if (determinant.abs() < _singularPivot) return null;
    return <double>[
      (valueSum * parameterSquareSum - parameterSum * crossSum) / determinant,
      (weightSum * crossSum - parameterSum * valueSum) / determinant,
    ];
  }

  /// 3x3 연립방정식 (부분 피벗 가우스 소거), 특이하면 null
  static List<double>? _solve3x3(
    List<List<double>> matrix,
    List<double> right,
  ) {
    final List<List<double>> rows = <List<double>>[
      for (int row = 0; row < 3; row++) <double>[...matrix[row], right[row]],
    ];
    for (int column = 0; column < 3; column++) {
      int pivotRow = column;
      for (int row = column + 1; row < 3; row++) {
        if (rows[row][column].abs() > rows[pivotRow][column].abs()) {
          pivotRow = row;
        }
      }
      if (rows[pivotRow][column].abs() < _singularPivot) return null;
      final List<double> swapped = rows[column];
      rows[column] = rows[pivotRow];
      rows[pivotRow] = swapped;
      for (int row = column + 1; row < 3; row++) {
        final double factor = rows[row][column] / rows[column][column];
        for (int index = column; index < 4; index++) {
          rows[row][index] -= factor * rows[column][index];
        }
      }
    }
    final List<double> solution = List<double>.filled(3, 0);
    for (int row = 2; row >= 0; row--) {
      double remainder = rows[row][3];
      for (int column = row + 1; column < 3; column++) {
        remainder -= rows[row][column] * solution[column];
      }
      solution[row] = remainder / rows[row][row];
    }
    return solution;
  }
}
