import 'dart:math' as math;

/// 범위 제한 비선형 최소제곱 (Levenberg-Marquardt): 유한 차분 야코비 > 감쇠 정규 방정식 > 비용이 줄면 채택·감쇠 완화
/// 변수는 매 걸음 범위 안으로 자름, 변수 척도로 차분 보폭·수렴 판정
class BoundedLeastSquaresSolver {
  const BoundedLeastSquaresSolver({
    required this.lowerBounds,
    required this.upperBounds,
    required this.variableScales,
    required this.maximumIterationCount,
  });

  final List<double> lowerBounds;
  final List<double> upperBounds;
  final List<double> variableScales;
  final int maximumIterationCount;

  // 한 반복에서 감쇠를 키우며 시도하는 걸음 수
  static const int _maximumStepAttemptCount = 8;
  // 유한 차분 보폭 = 변수 척도 x 비율
  static const double _differenceStepPerScale = 0.05;
  // 수렴: 모든 걸음이 변수 척도의 이 비율 미만
  static const double _negligibleStepPerScale = 1e-3;

  /// residualsOf: 변수 > 잔차 목록, start: 시작 변수. 비용 = 잔차 제곱합
  ({List<double> variables, double cost}) solve(
    List<double> Function(List<double> variables) residualsOf,
    List<double> start,
  ) {
    List<double> variables = clamp(start);
    List<double> residuals = residualsOf(variables);
    double cost = _dot(residuals, residuals);
    double damping = 1e-2;
    for (int iteration = 0; iteration < maximumIterationCount; iteration++) {
      final List<List<double>> jacobian = _jacobianOf(
        residualsOf,
        variables,
        residuals,
      );
      final (List<List<double>> normal, List<double> gradient) =
          _normalEquations(jacobian, residuals);
      bool isImproved = false;
      List<double> step = List<double>.filled(variables.length, 0);
      for (int attempt = 0; attempt < _maximumStepAttemptCount; attempt++) {
        step = _solveDamped(normal, gradient, damping);
        final List<double> candidate = clamp(<double>[
          for (int index = 0; index < variables.length; index++)
            variables[index] + step[index],
        ]);
        final List<double> candidateResiduals = residualsOf(candidate);
        final double candidateCost = _dot(
          candidateResiduals,
          candidateResiduals,
        );
        if (candidateCost < cost) {
          variables = candidate;
          residuals = candidateResiduals;
          cost = candidateCost;
          damping = math.max(damping / 3, 1e-6);
          isImproved = true;
          break;
        }
        damping *= 4;
      }
      if (!isImproved || _isStepNegligible(step)) break;
    }
    return (variables: variables, cost: cost);
  }

  List<double> clamp(List<double> variables) => <double>[
    for (int index = 0; index < variables.length; index++)
      variables[index].clamp(lowerBounds[index], upperBounds[index]),
  ];

  /// 변수 값이 범위 끝(척도 절반 안쪽)에 붙었는지
  bool isAtBound(int index, double variable) {
    final double margin = variableScales[index] * 0.5;
    return variable <= lowerBounds[index] + margin ||
        variable >= upperBounds[index] - margin;
  }

  List<List<double>> _jacobianOf(
    List<double> Function(List<double> variables) residualsOf,
    List<double> variables,
    List<double> residuals,
  ) {
    final List<List<double>> columns = <List<double>>[];
    for (int index = 0; index < variables.length; index++) {
      final double delta = variableScales[index] * _differenceStepPerScale;
      final List<double> moved = List<double>.of(variables)..[index] += delta;
      final List<double> movedResiduals = residualsOf(clamp(moved));
      columns.add(<double>[
        for (int row = 0; row < residuals.length; row++)
          (movedResiduals[row] - residuals[row]) / delta,
      ]);
    }
    return columns;
  }

  /// 야코비(열 목록) > JᵀJ, Jᵀr
  static (List<List<double>>, List<double>) _normalEquations(
    List<List<double>> columns,
    List<double> residuals,
  ) {
    final int size = columns.length;
    final List<List<double>> normal = <List<double>>[
      for (int row = 0; row < size; row++)
        <double>[
          for (int column = 0; column < size; column++)
            _dot(columns[row], columns[column]),
        ],
    ];
    final List<double> gradient = <double>[
      for (int row = 0; row < size; row++) _dot(columns[row], residuals),
    ];
    return (normal, gradient);
  }

  /// (JᵀJ + λ·diag(JᵀJ)) step = -Jᵀr (부분 피벗 가우스 소거, 특이하면 0 걸음)
  static List<double> _solveDamped(
    List<List<double>> normal,
    List<double> gradient,
    double damping,
  ) {
    final int size = gradient.length;
    final List<List<double>> augmented = <List<double>>[
      for (int row = 0; row < size; row++)
        <double>[
          for (int column = 0; column < size; column++)
            normal[row][column] +
                (row == column ? damping * normal[row][row] + 1e-9 : 0),
          -gradient[row],
        ],
    ];
    for (int pivot = 0; pivot < size; pivot++) {
      int bestRow = pivot;
      for (int row = pivot + 1; row < size; row++) {
        if (augmented[row][pivot].abs() > augmented[bestRow][pivot].abs()) {
          bestRow = row;
        }
      }
      final List<double> swapped = augmented[pivot];
      augmented[pivot] = augmented[bestRow];
      augmented[bestRow] = swapped;
      final double pivotValue = augmented[pivot][pivot];
      if (pivotValue.abs() < 1e-15) return List<double>.filled(size, 0);
      for (int row = pivot + 1; row < size; row++) {
        final double factor = augmented[row][pivot] / pivotValue;
        for (int column = pivot; column <= size; column++) {
          augmented[row][column] -= factor * augmented[pivot][column];
        }
      }
    }
    final List<double> solution = List<double>.filled(size, 0);
    for (int row = size - 1; row >= 0; row--) {
      double sum = augmented[row][size];
      for (int column = row + 1; column < size; column++) {
        sum -= augmented[row][column] * solution[column];
      }
      solution[row] = sum / augmented[row][row];
    }
    return solution;
  }

  bool _isStepNegligible(List<double> step) {
    for (int index = 0; index < step.length; index++) {
      if ((step[index] / variableScales[index]).abs() >=
          _negligibleStepPerScale) {
        return false;
      }
    }
    return true;
  }

  static double _dot(List<double> first, List<double> second) {
    double sum = 0;
    for (int index = 0; index < first.length; index++) {
      sum += first[index] * second[index];
    }
    return sum;
  }
}
