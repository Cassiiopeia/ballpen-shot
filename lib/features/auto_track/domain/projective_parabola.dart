import 'dart:math' as math;

/// 시각·위치 점 (초, px)
typedef TimedPixelPoint = ({double timeSeconds, double x, double y});

/// 투영 포물선 (깊이 변화 반영, 변수 6개): x = (a0 + a1 t) / (1 + w t), y = (b0 + b1 t + b2 t²) / (1 + w t)
/// 카메라에서 멀어지는 공의 원근 축소를 분모 1 + w t 로 표현 (t = 기준 시각부터 초)
class ProjectiveParabola {
  const ProjectiveParabola({
    required this.originSeconds,
    required this.horizontal,
    required this.vertical,
    required this.depthRate,
  });

  // 시각 기준 (초): t = 시각 - originSeconds
  final double originSeconds;
  // 가로 분자 계수 (a0, a1), 세로 분자 계수 (b0, b1, b2)
  final List<double> horizontal;
  final List<double> vertical;
  // 깊이 변화율 w (1/초)
  final double depthRate;

  /// 깊이 항 1 + w t
  double depthTermAt(double timeSeconds) =>
      1 + depthRate * (timeSeconds - originSeconds);

  /// 시각 > 위치 (px)
  ({double x, double y}) positionAt(double timeSeconds) {
    final double t = timeSeconds - originSeconds;
    final double depth = 1 + depthRate * t;
    return (
      x: (horizontal[0] + horizontal[1] * t) / depth,
      y: (vertical[0] + vertical[1] * t + vertical[2] * t * t) / depth,
    );
  }

  /// 점 하나의 맞춤 오차 (px)
  double residualAt(TimedPixelPoint point) {
    final ({double x, double y}) fitted = positionAt(point.timeSeconds);
    return math.sqrt(
      math.pow(fitted.x - point.x, 2) + math.pow(fitted.y - point.y, 2),
    );
  }
}

/// 투영 포물선 맞춤: w 고정이면 분자 계수가 선형 최소제곱 > w 하나만 격자 + 황금 분할 탐색 (기하 오차 최소)
abstract final class ProjectiveParabolaFitter {
  // w 탐색 범위: 하한은 마지막 시각에 깊이 항이 이 값까지 줄어드는 w, 상한 (1/초)
  static const double minimumDepthTermForSearch = 0.05;
  static const double maximumDepthRate = 8;
  // 격자 칸 수, 황금 분할 반복 수
  static const int gridStepCount = 160;
  static const int goldenIterationCount = 40;

  /// 점(시간순, 4개 이상) > 맞춘 곡선 (선형 계 풀이가 안 되면 null)
  static ProjectiveParabola? fit(List<TimedPixelPoint> points) {
    if (points.length < 4) return null;
    final double origin = points.first.timeSeconds;
    final double lastT = points.last.timeSeconds - origin;
    if (lastT <= 0) return null;
    final double lowerRate = (minimumDepthTermForSearch - 1) / lastT;
    // 격자에서 가장 좋은 칸 > 이웃 두 칸 사이 황금 분할
    final double step = (maximumDepthRate - lowerRate) / gridStepCount;
    double bestRate = lowerRate;
    double bestCost = double.infinity;
    for (int index = 0; index <= gridStepCount; index++) {
      final double rate = lowerRate + step * index;
      final double cost = _costAt(points, origin, rate);
      if (cost < bestCost) {
        bestCost = cost;
        bestRate = rate;
      }
    }
    final double refinedRate = _refineByGoldenSection(
      points,
      origin,
      math.max(lowerRate, bestRate - step),
      math.min(maximumDepthRate, bestRate + step),
    );
    return _fitAtRate(points, origin, refinedRate);
  }

  static double _refineByGoldenSection(
    List<TimedPixelPoint> points,
    double origin,
    double lower,
    double upper,
  ) {
    const double ratio = 0.6180339887498949;
    double left = upper - ratio * (upper - lower);
    double right = lower + ratio * (upper - lower);
    double leftCost = _costAt(points, origin, left);
    double rightCost = _costAt(points, origin, right);
    for (int round = 0; round < goldenIterationCount; round++) {
      if (leftCost < rightCost) {
        upper = right;
        right = left;
        rightCost = leftCost;
        left = upper - ratio * (upper - lower);
        leftCost = _costAt(points, origin, left);
      } else {
        lower = left;
        left = right;
        leftCost = rightCost;
        right = lower + ratio * (upper - lower);
        rightCost = _costAt(points, origin, right);
      }
    }
    return (lower + upper) / 2;
  }

  /// w 고정 > 제곱 오차 합 (풀이 실패는 무한대)
  static double _costAt(
    List<TimedPixelPoint> points,
    double origin,
    double rate,
  ) {
    final ProjectiveParabola? curve = _fitAtRate(points, origin, rate);
    if (curve == null) return double.infinity;
    double total = 0;
    for (final TimedPixelPoint point in points) {
      total += math.pow(curve.residualAt(point), 2);
    }
    return total;
  }

  /// w 고정 > 분자 계수 선형 최소제곱 (기저: t^k / (1 + w t))
  static ProjectiveParabola? _fitAtRate(
    List<TimedPixelPoint> points,
    double origin,
    double rate,
  ) {
    final List<List<double>> bases = <List<double>>[];
    for (final TimedPixelPoint point in points) {
      final double t = point.timeSeconds - origin;
      final double depth = 1 + rate * t;
      if (depth <= 0) return null;
      bases.add(<double>[1 / depth, t / depth, t * t / depth]);
    }
    final List<double>? horizontal = _solveLeastSquares(bases, <double>[
      for (final TimedPixelPoint point in points) point.x,
    ], 2);
    final List<double>? vertical = _solveLeastSquares(bases, <double>[
      for (final TimedPixelPoint point in points) point.y,
    ], 3);
    if (horizontal == null || vertical == null) return null;
    return ProjectiveParabola(
      originSeconds: origin,
      horizontal: horizontal,
      vertical: vertical,
      depthRate: rate,
    );
  }

  /// 기저 앞 count 개로 정규 방정식 > 가우스 소거 (특이 행렬이면 null)
  static List<double>? _solveLeastSquares(
    List<List<double>> bases,
    List<double> targets,
    int count,
  ) {
    final List<List<double>> matrix = <List<double>>[
      for (int row = 0; row < count; row++) List<double>.filled(count + 1, 0),
    ];
    for (int index = 0; index < bases.length; index++) {
      for (int row = 0; row < count; row++) {
        for (int column = 0; column < count; column++) {
          matrix[row][column] += bases[index][row] * bases[index][column];
        }
        matrix[row][count] += bases[index][row] * targets[index];
      }
    }
    for (int pivot = 0; pivot < count; pivot++) {
      int bestRow = pivot;
      for (int row = pivot + 1; row < count; row++) {
        if (matrix[row][pivot].abs() > matrix[bestRow][pivot].abs()) {
          bestRow = row;
        }
      }
      if (matrix[bestRow][pivot].abs() < 1e-12) return null;
      final List<double> swapped = matrix[pivot];
      matrix[pivot] = matrix[bestRow];
      matrix[bestRow] = swapped;
      for (int row = 0; row < count; row++) {
        if (row == pivot) continue;
        final double factor = matrix[row][pivot] / matrix[pivot][pivot];
        for (int column = pivot; column <= count; column++) {
          matrix[row][column] -= factor * matrix[pivot][column];
        }
      }
    }
    return <double>[
      for (int row = 0; row < count; row++)
        matrix[row][count] / matrix[row][row],
    ];
  }
}
