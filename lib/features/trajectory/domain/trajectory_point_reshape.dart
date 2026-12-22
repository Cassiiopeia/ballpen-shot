import 'dart:ui';

import 'trajectory_point.dart';

/// 점 끌기 모양 보정 (#645): 끈 점만 옮기면 바늘 꺾임 > 이웃 점이 시간에 따라 매끄럽게 따라감
/// 첫 점(발사)과 끝 점(착지)은 제자리 (끈 점이 그 둘이면 그 점은 옮김)
abstract final class TrajectoryPointReshape {
  /// points[index]를 target으로 옮긴 점 목록 (끈 점은 target 그대로)
  static List<TrajectoryPoint> move(
    List<TrajectoryPoint> points,
    int index,
    Offset target,
  ) {
    final Offset delta = target - points[index].position;
    return <TrajectoryPoint>[
      for (int other = 0; other < points.length; other++)
        TrajectoryPoint(
          time: points[other].time,
          position: other == index
              ? target
              : points[other].position + delta * _weight(points, other, index),
        ),
    ];
  }

  /// 양끝 0, 사이는 시각 비율의 smoothstep
  static double _weight(List<TrajectoryPoint> points, int other, int dragged) {
    final Duration end = other < dragged ? points.first.time : points.last.time;
    final int span = (points[dragged].time - end).inMicroseconds;
    if (span == 0) return 0;
    final double ratio = (points[other].time - end).inMicroseconds / span;
    return ratio * ratio * (3 - 2 * ratio);
  }
}
