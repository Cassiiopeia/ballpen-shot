import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 꼬리 시작 모습: 시작 점과 그 자리의 속도 (화면 비율/초)
class TrajectoryTailStart {
  const TrajectoryTailStart._(this.point, this.velocity);

  // 끝 속도를 재는 최소 시간 (초, 점 하나의 흔들림 완화)
  static const double _velocityWindowSeconds = 0.2;

  final TrajectoryPoint point;
  final Offset velocity;

  bool get isRising => velocity.dy < 0;

  /// 외삽 꼬리의 시작: 마지막 관측 점과 그 속도 (관측이 1점이면 꼬리 첫 점 방향)
  factory TrajectoryTailStart.of(
    BallFlight flight,
    TrajectoryExtrapolatedTail tail,
  ) {
    final List<TrajectoryPoint> observed = <TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        if (!tail.isExtrapolated(point.time)) point,
    ];
    return TrajectoryTailStart._(
      observed.isEmpty ? flight.points.first : observed.last,
      toEndVelocity(
        observed.length >= 2 ? observed : flight.points.take(2).toList(),
      ),
    );
  }

  /// 끝 속도: 마지막 점과 그보다 _velocityWindowSeconds 이상 앞선 점 (없으면 첫 점)
  static Offset toEndVelocity(List<TrajectoryPoint> points) {
    final TrajectoryPoint end = points.last;
    final TrajectoryPoint earlier = points.lastWhere(
      (TrajectoryPoint point) =>
          TrajectoryCurveFitting.toSeconds(end.time - point.time) >=
          _velocityWindowSeconds,
      orElse: () => points.first,
    );
    final double seconds = TrajectoryCurveFitting.toSeconds(
      end.time - earlier.time,
    );
    return seconds > 0
        ? (end.position - earlier.position) / seconds
        : Offset.zero;
  }
}
