import 'dart:math' as math;

import 'corner_feature_detector.dart';
import 'plane_transform.dart';

/// 닮음 변환 맞춤 결과: 출발 > 도착 변환, 인라이어 수
typedef SimilarityFit = ({PlaneTransform transform, int inlierCount});

/// 점 짝 > 닮음 변환 (이동·회전·균일 배율) RANSAC (원본: OpenCV estimateAffinePartial2D)
/// 두 점 무작위 표본 > 오차 문턱 안 인라이어 최다 > 인라이어 최소제곱 다듬기 (골퍼·클럽 같은 이상치 제거)
abstract final class SimilarityRansacFitter {
  // 인라이어 거리 문턱 (px, flightlib 값), 반복 상한, 신뢰도 (OpenCV 기본값)
  static const double inlierThresholdPixels = 1;
  static const int maximumIterations = 2000;
  static const double confidence = 0.99;
  // 표본 난수 씨앗 (같은 입력 > 같은 결과)
  static const int randomSeed = 20261205;

  static SimilarityFit? fit(List<FeaturePoint> from, List<FeaturePoint> to) {
    if (from.length < 2) return null;
    final math.Random random = math.Random(randomSeed);
    List<bool>? bestInliers;
    int bestCount = 0;
    int iterationLimit = maximumIterations;
    for (int iteration = 0; iteration < iterationLimit; iteration++) {
      final int first = random.nextInt(from.length);
      int second = random.nextInt(from.length - 1);
      if (second >= first) second++;
      final PlaneTransform? candidate = _fromTwoPairs(
        from[first],
        from[second],
        to[first],
        to[second],
      );
      if (candidate == null) continue;
      final List<bool> inliers = _inliersOf(candidate, from, to);
      final int count = inliers.where((bool isInlier) => isInlier).length;
      if (count > bestCount) {
        bestCount = count;
        bestInliers = inliers;
        iterationLimit = _updatedIterationLimit(
          count / from.length,
          iterationLimit,
        );
      }
    }
    if (bestInliers == null) return null;
    final PlaneTransform? refined = _leastSquares(from, to, bestInliers);
    return refined == null
        ? null
        : (transform: refined, inlierCount: bestCount);
  }

  /// 두 점 짝 > 닮음 변환 (두 출발점이 겹치면 null)
  static PlaneTransform? _fromTwoPairs(
    FeaturePoint fromA,
    FeaturePoint fromB,
    FeaturePoint toA,
    FeaturePoint toB,
  ) {
    final double fromX = fromB.x - fromA.x, fromY = fromB.y - fromA.y;
    final double toX = toB.x - toA.x, toY = toB.y - toA.y;
    final double length = fromX * fromX + fromY * fromY;
    if (length < 1e-9) return null;
    // to = [a -b; b a] from + t
    final double a = (fromX * toX + fromY * toY) / length;
    final double b = (fromX * toY - fromY * toX) / length;
    return _similarity(
      a,
      b,
      toA.x - (a * fromA.x - b * fromA.y),
      toA.y - (b * fromA.x + a * fromA.y),
    );
  }

  static List<bool> _inliersOf(
    PlaneTransform transform,
    List<FeaturePoint> from,
    List<FeaturePoint> to,
  ) {
    const double limit = inlierThresholdPixels * inlierThresholdPixels;
    final List<double> m = transform.matrix;
    return <bool>[
      for (int index = 0; index < from.length; index++)
        _squaredError(m, from[index], to[index]) <= limit,
    ];
  }

  static double _squaredError(
    List<double> m,
    FeaturePoint from,
    FeaturePoint to,
  ) {
    final double dx = m[0] * from.x + m[1] * from.y + m[2] - to.x;
    final double dy = m[3] * from.x + m[4] * from.y + m[5] - to.y;
    return dx * dx + dy * dy;
  }

  /// 인라이어 비율 > 신뢰도를 채우는 반복 수 (줄이기만)
  static int _updatedIterationLimit(double inlierRatio, int current) {
    final double allInlierChance = math.pow(inlierRatio, 2).toDouble();
    if (allInlierChance >= 1) return 0;
    if (allInlierChance <= 0) return current;
    final double needed =
        math.log(1 - confidence) / math.log(1 - allInlierChance);
    return needed.isFinite ? math.min(current, needed.ceil()) : current;
  }

  /// 인라이어 전체 최소제곱 닮음 변환 (중심 맞춘 뒤 닫힌 해)
  static PlaneTransform? _leastSquares(
    List<FeaturePoint> from,
    List<FeaturePoint> to,
    List<bool> inliers,
  ) {
    double count = 0, fromX = 0, fromY = 0, toX = 0, toY = 0;
    for (int index = 0; index < from.length; index++) {
      if (!inliers[index]) continue;
      count++;
      fromX += from[index].x;
      fromY += from[index].y;
      toX += to[index].x;
      toY += to[index].y;
    }
    fromX /= count;
    fromY /= count;
    toX /= count;
    toY /= count;
    double dot = 0, cross = 0, length = 0;
    for (int index = 0; index < from.length; index++) {
      if (!inliers[index]) continue;
      final double px = from[index].x - fromX, py = from[index].y - fromY;
      final double qx = to[index].x - toX, qy = to[index].y - toY;
      dot += px * qx + py * qy;
      cross += px * qy - py * qx;
      length += px * px + py * py;
    }
    if (length < 1e-9) return null;
    final double a = dot / length, b = cross / length;
    return _similarity(
      a,
      b,
      toX - (a * fromX - b * fromY),
      toY - (b * fromX + a * fromY),
    );
  }

  static PlaneTransform _similarity(double a, double b, double x, double y) =>
      PlaneTransform(<double>[a, -b, x, b, a, y, 0, 0, 1]);
}
