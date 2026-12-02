/// 최소화 결과: 최적 변수와 그때의 비용
typedef MinimizationResult = ({List<double> variables, double cost});

/// 도함수 없는 최소화 (Nelder-Mead 단체법): 시작점 + 변수별 초기 보폭 > 비용이 가장 작은 변수
/// 반사 > 확장 > 수축 > 축소 순으로 단체를 줄여 감, 비용은 시작점보다 나빠지지 않음
abstract final class SimplexMinimizer {
  // 반사·확장·수축·축소 계수
  static const double _reflection = 1;
  static const double _expansion = 2;
  static const double _contraction = 0.5;
  static const double _shrink = 0.5;

  static MinimizationResult minimize({
    required List<double> startVariables,
    required List<double> initialSteps,
    required double Function(List<double> variables) computeCost,
    int maximumIterations = 120,
    double costTolerance = 1e-6,
  }) {
    final int dimension = startVariables.length;
    final List<List<double>> vertices = <List<double>>[
      List<double>.of(startVariables),
      for (int index = 0; index < dimension; index++)
        List<double>.of(startVariables)..[index] += initialSteps[index],
    ];
    final List<double> costs = <double>[
      for (final List<double> vertex in vertices) computeCost(vertex),
    ];
    for (int iteration = 0; iteration < maximumIterations; iteration++) {
      final List<int> order = List<int>.generate(
        vertices.length,
        (int index) => index,
      )..sort((int first, int second) => costs[first].compareTo(costs[second]));
      final int bestIndex = order.first;
      final int worstIndex = order.last;
      final int secondWorstIndex = order[order.length - 2];
      if ((costs[worstIndex] - costs[bestIndex]).abs() < costTolerance) break;
      final List<double> centroid = _centroidWithout(vertices, worstIndex);
      final List<double> reflected = _moveFrom(
        centroid,
        vertices[worstIndex],
        _reflection,
      );
      final double reflectedCost = computeCost(reflected);
      if (reflectedCost < costs[bestIndex]) {
        final List<double> expanded = _moveFrom(
          centroid,
          vertices[worstIndex],
          _expansion,
        );
        final double expandedCost = computeCost(expanded);
        _replace(
          vertices,
          costs,
          worstIndex,
          expandedCost < reflectedCost ? expanded : reflected,
          expandedCost < reflectedCost ? expandedCost : reflectedCost,
        );
      } else if (reflectedCost < costs[secondWorstIndex]) {
        _replace(vertices, costs, worstIndex, reflected, reflectedCost);
      } else {
        final List<double> contracted = _moveFrom(
          centroid,
          vertices[worstIndex],
          -_contraction,
        );
        final double contractedCost = computeCost(contracted);
        if (contractedCost < costs[worstIndex]) {
          _replace(vertices, costs, worstIndex, contracted, contractedCost);
        } else {
          _shrinkToward(vertices, costs, bestIndex, computeCost);
        }
      }
    }
    int bestIndex = 0;
    for (int index = 1; index < vertices.length; index++) {
      if (costs[index] < costs[bestIndex]) bestIndex = index;
    }
    return (variables: vertices[bestIndex], cost: costs[bestIndex]);
  }

  /// 가장 나쁜 꼭짓점을 뺀 나머지의 중심
  static List<double> _centroidWithout(
    List<List<double>> vertices,
    int excludedIndex,
  ) {
    final int dimension = vertices.first.length;
    final List<double> centroid = List<double>.filled(dimension, 0);
    for (int vertexIndex = 0; vertexIndex < vertices.length; vertexIndex++) {
      if (vertexIndex == excludedIndex) continue;
      for (int index = 0; index < dimension; index++) {
        centroid[index] += vertices[vertexIndex][index] / dimension;
      }
    }
    return centroid;
  }

  /// 중심에서 나쁜 꼭짓점 반대 방향으로 coefficient배 이동한 점 (음수면 나쁜 쪽으로 수축)
  static List<double> _moveFrom(
    List<double> centroid,
    List<double> worst,
    double coefficient,
  ) => <double>[
    for (int index = 0; index < centroid.length; index++)
      centroid[index] + coefficient * (centroid[index] - worst[index]),
  ];

  static void _replace(
    List<List<double>> vertices,
    List<double> costs,
    int index,
    List<double> vertex,
    double cost,
  ) {
    vertices[index] = vertex;
    costs[index] = cost;
  }

  static void _shrinkToward(
    List<List<double>> vertices,
    List<double> costs,
    int bestIndex,
    double Function(List<double> variables) computeCost,
  ) {
    for (int vertexIndex = 0; vertexIndex < vertices.length; vertexIndex++) {
      if (vertexIndex == bestIndex) continue;
      vertices[vertexIndex] = <double>[
        for (int index = 0; index < vertices[vertexIndex].length; index++)
          vertices[bestIndex][index] +
              _shrink *
                  (vertices[vertexIndex][index] - vertices[bestIndex][index]),
      ];
      costs[vertexIndex] = computeCost(vertices[vertexIndex]);
    }
  }
}
