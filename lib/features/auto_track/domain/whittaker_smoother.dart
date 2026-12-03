import 'dart:math' as math;

/// Whittaker 평활 (불균등 간격): 가중 잔차² + 세기 x Σ 구간폭 x 2차 나눗셈 차분² 최소화
/// 연립이 5대각 대칭 양의 정부호라 피벗 없는 띠 소거로 O(n)
abstract final class WhittakerSmoother {
  // 같은 위치 점 사이 거리 하한 (0 나눗셈 방지)
  static const double _minimumSpacing = 1e-9;

  /// (W + λ·Σ 구간폭·2차 차분²) z = W·좌표: 5대각 대칭 양의 정부호라 피벗 없는 띠 소거
  static List<double> solve(
    List<double> parameters,
    List<double> coordinates,
    List<double> weights,
    double strength,
  ) {
    final int count = coordinates.length;
    // band[row][column - row + 2]: 주대각 ±2칸
    final List<List<double>> band = <List<double>>[
      for (int row = 0; row < count; row++) List<double>.filled(5, 0),
    ];
    final List<double> right = <double>[
      for (int row = 0; row < count; row++) weights[row] * coordinates[row],
    ];
    for (int row = 0; row < count; row++) {
      band[row][2] = weights[row];
    }
    // 안쪽 점마다 2차 나눗셈 차분 계수 3개의 외적을 더함
    for (int center = 1; center < count - 1; center++) {
      final double lowerSpacing = math.max(
        parameters[center] - parameters[center - 1],
        _minimumSpacing,
      );
      final double upperSpacing = math.max(
        parameters[center + 1] - parameters[center],
        _minimumSpacing,
      );
      final double spacingSum = lowerSpacing + upperSpacing;
      final List<double> coefficients = <double>[
        2 / (lowerSpacing * spacingSum),
        -2 / (lowerSpacing * upperSpacing),
        2 / (upperSpacing * spacingSum),
      ];
      final double scale = strength * spacingSum / 2;
      for (int first = 0; first < 3; first++) {
        for (int second = 0; second < 3; second++) {
          band[center - 1 + first][second - first + 2] +=
              scale * coefficients[first] * coefficients[second];
        }
      }
    }
    // 전진 소거 (아래 2칸)
    for (int pivotRow = 0; pivotRow < count; pivotRow++) {
      final double pivot = band[pivotRow][2];
      for (int below = 1; below <= 2 && pivotRow + below < count; below++) {
        final int row = pivotRow + below;
        final double factor = band[row][2 - below] / pivot;
        if (factor == 0) continue;
        for (int offset = 0; offset <= 2; offset++) {
          if (pivotRow + offset >= count) break;
          band[row][pivotRow + offset - row + 2] -=
              factor * band[pivotRow][offset + 2];
        }
        right[row] -= factor * right[pivotRow];
      }
    }
    // 후진 대입 (위 2칸)
    final List<double> solution = List<double>.filled(count, 0);
    for (int row = count - 1; row >= 0; row--) {
      double sum = right[row];
      for (int offset = 1; offset <= 2 && row + offset < count; offset++) {
        sum -= band[row][offset + 2] * solution[row + offset];
      }
      solution[row] = sum / band[row][2];
    }
    return solution;
  }
}
