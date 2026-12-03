import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/quadratic_path.dart';

/// 점 > 2차 곡선 위 가장 가까운 매개변수 (시간순 비감소)
abstract final class QuadraticPathProjector {
  // 투영 탐색: 매개변수 범위(정규화 구간 양옆 여유), 거친 칸 수, 세밀화 반복
  static const double projectionMargin = 0.2;
  static const int projectionCoarseCount = 140;
  static const int projectionRefineCount = 70;
  // 이보다 좁은 매개변수 구간은 접힌 것으로 봄
  static const double _minimumParameterSpan = 1e-9;

  /// 점들을 곡선에 투영 > 매개변수 (비감소로 보정). 0..1로 맞춘 값, 구간이 접히면 null
  static List<double>? projectAllNormalized(
    QuadraticPath path,
    List<Offset> points,
  ) {
    final List<double> projected = projectAll(path, points);
    final double span = projected.last - projected.first;
    if (span < _minimumParameterSpan) return null;
    return <double>[
      for (final double parameter in projected)
        (parameter - projected.first) / span,
    ];
  }

  static List<double> projectAll(QuadraticPath path, List<Offset> points) {
    final List<double> projected = <double>[];
    for (final Offset point in points) {
      final double parameter = _projectOne(path, point);
      projected.add(
        projected.isEmpty ? parameter : math.max(parameter, projected.last),
      );
    }
    return projected;
  }

  /// 점에서 곡선 위 가장 가까운 매개변수: 거친 탐색 > 이웃 구간 삼분 탐색
  static double _projectOne(QuadraticPath path, Offset point) {
    const double rangeStart = -projectionMargin;
    const double rangeLength = 1 + 2 * projectionMargin;
    const double step = rangeLength / projectionCoarseCount;
    double bestParameter = rangeStart;
    double bestDistance = double.infinity;
    for (int index = 0; index <= projectionCoarseCount; index++) {
      final double parameter = rangeStart + step * index;
      final double distance =
          (path.positionAt(parameter) - point).distanceSquared;
      if (distance < bestDistance) {
        bestDistance = distance;
        bestParameter = parameter;
      }
    }
    double low = bestParameter - step;
    double high = bestParameter + step;
    for (int round = 0; round < projectionRefineCount; round++) {
      final double firstThird = low + (high - low) / 3;
      final double secondThird = high - (high - low) / 3;
      if ((path.positionAt(firstThird) - point).distanceSquared <
          (path.positionAt(secondThird) - point).distanceSquared) {
        high = secondThird;
      } else {
        low = firstThird;
      }
    }
    return (low + high) / 2;
  }
}
