import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/polyline_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_apex_turn.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 맞춘 곡선을 착지까지 닿는 곡선 쪽으로 섞는 정도
/// 대상: 좌우가 뒤집힌 착지 | 점 3개 타구에서 직접 끈 착지. 착지나 꼭대기를 크게 놓칠수록 1
abstract final class TrajectoryReachingWeight {
  // 선 끝이 착지에 닿았다고 보는 거리 (화면 비율)
  static const double _landingReachTolerance = 0.005;
  // 꼭대기를 놓쳤다고 보는 거리, 여기서 _fullReachingMiss 더 벗어나면 닿는 곡선만 씀 (화면 비율)
  static const double _apexMissTolerance = 0.02;
  static const double _fullReachingMiss = 0.03;
  // 좌우가 이만큼 더 뒤집히면 닿는 곡선만 씀 (화면 비율)
  static const double _fullReversedShift = 0.08;

  /// 0 (맞춘 곡선 그대로) ~ 1 (닿는 곡선)
  static double of(
    TrajectoryCurve curve,
    List<TrajectoryPoint> points, {
    required bool isThreePointDrag,
  }) {
    final List<Offset> positions = <Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ];
    final double reversedShift = TrajectoryApexTurn.toReversedShift(positions);
    final bool isPastApex = reversedShift > 0;
    if (!isPastApex && !isThreePointDrag) return 0;
    final double landingMiss =
        (curve.samples.last - positions.last).distance - _landingReachTolerance;
    final double apexMiss = isPastApex
        ? toPolylineDistance(
                curve.samples,
                positions.reduce(
                  (Offset highest, Offset position) =>
                      position.dy < highest.dy ? position : highest,
                ),
              ) -
              _apexMissTolerance
        : 0;
    final double missWeight =
        (math.max(landingMiss, apexMiss) / _fullReachingMiss).clamp(0.0, 1.0);
    // 여러 점 타구는 좌우가 뒤집히기 시작하는 경계에서 0부터 올려 곡선이 한 번에 바뀌지 않게 함
    return isThreePointDrag
        ? missWeight
        : math.min(
            missWeight,
            (reversedShift / _fullReversedShift).clamp(0.0, 1.0),
          );
  }
}
