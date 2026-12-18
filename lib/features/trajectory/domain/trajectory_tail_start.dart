import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 꼬리 시작 속도 (화면 비율/초): 관측 끝 점의 속도
abstract final class TrajectoryTailStart {
  // 끝 속도를 재는 최소 시간 (초, 점 하나의 흔들림 완화)
  static const double _velocityWindowSeconds = 0.2;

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
