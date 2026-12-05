/// 비행 점 하나: 프레임(순번), 위치 px
typedef FlightFramePoint = ({int frame, double x, double y});

/// 비행 이어짐 예측 (#227): 최근 점 > 등가속(2차) 외삽 위치
/// 정점 근처 중력 꺾임·원근 감속을 반영 (등속 외삽은 놓친 구간이 길면 정점 뒤 하강 점을 못 받음)
abstract final class FlightContinuationPredictor {
  // 맞춤에 쓰는 최근 점 수 상한·하한 (2차 계수 3개 + 잡음 여유 1)
  static const int fitPointCount = 6;
  static const int minimumFitPointCount = 4;
  // 연립 행렬식 하한 (같은 프레임 점만 있을 때 등 풀 수 없음)
  static const double _minimumDeterminant = 1e-9;

  /// 최근 점(프레임순, 마지막 fitPointCount개 사용) > targetFrame 예측 위치 (점 부족·풀 수 없으면 null)
  static ({double x, double y})? predictAt(
    List<FlightFramePoint> points,
    int targetFrame,
  ) {
    if (points.length < minimumFitPointCount) return null;
    final List<FlightFramePoint> recent = points.sublist(
      points.length -
          (points.length < fitPointCount ? points.length : fitPointCount),
    );
    // 시각 원점 = 마지막 점 (외삽 수치 안정)
    final int originFrame = recent.last.frame;
    final List<double> times = <double>[
      for (final FlightFramePoint point in recent)
        (point.frame - originFrame).toDouble(),
    ];
    final List<double>? xCoefficients = _fitQuadratic(times, <double>[
      for (final FlightFramePoint point in recent) point.x,
    ]);
    final List<double>? yCoefficients = _fitQuadratic(times, <double>[
      for (final FlightFramePoint point in recent) point.y,
    ]);
    if (xCoefficients == null || yCoefficients == null) return null;
    final double time = (targetFrame - originFrame).toDouble();
    return (
      x: _evaluate(xCoefficients, time),
      y: _evaluate(yCoefficients, time),
    );
  }

  /// 최소제곱 2차 맞춤 > 계수 [c0, c1, c2] (좌표 = c0 + c1·t + c2·t²)
  static List<double>? _fitQuadratic(
    List<double> times,
    List<double> coordinates,
  ) {
    // 정규 방정식 합: Σt^k (k 0..4), Σ좌표·t^k (k 0..2)
    final List<double> timePowerSums = List<double>.filled(5, 0);
    final List<double> valueSums = List<double>.filled(3, 0);
    for (int index = 0; index < times.length; index++) {
      double power = 1;
      for (int degree = 0; degree < 5; degree++) {
        timePowerSums[degree] += power;
        if (degree < 3) valueSums[degree] += coordinates[index] * power;
        power *= times[index];
      }
    }
    final List<List<double>> matrix = <List<double>>[
      <double>[timePowerSums[0], timePowerSums[1], timePowerSums[2]],
      <double>[timePowerSums[1], timePowerSums[2], timePowerSums[3]],
      <double>[timePowerSums[2], timePowerSums[3], timePowerSums[4]],
    ];
    final double determinant = _determinantOf(matrix);
    if (determinant.abs() < _minimumDeterminant) return null;
    // 크라메르 공식 (열 하나를 값 합으로 바꾼 행렬식 / 행렬식)
    return <double>[
      for (int column = 0; column < 3; column++)
        _determinantOf(<List<double>>[
              for (int row = 0; row < 3; row++)
                <double>[
                  for (int index = 0; index < 3; index++)
                    index == column ? valueSums[row] : matrix[row][index],
                ],
            ]) /
            determinant,
    ];
  }

  static double _determinantOf(List<List<double>> matrix) =>
      matrix[0][0] *
          (matrix[1][1] * matrix[2][2] - matrix[1][2] * matrix[2][1]) -
      matrix[0][1] *
          (matrix[1][0] * matrix[2][2] - matrix[1][2] * matrix[2][0]) +
      matrix[0][2] *
          (matrix[1][0] * matrix[2][1] - matrix[1][1] * matrix[2][0]);

  static double _evaluate(List<double> coefficients, double time) =>
      coefficients[0] + coefficients[1] * time + coefficients[2] * time * time;
}
