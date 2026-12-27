import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'followed_path.dart';
import 'trajectory_point.dart';

/// 점 끌기 모양 보정 (#645): 끈 점만 옮기면 바늘 꺾임 > 이웃 점이 시간에 따라 매끄럽게 따라감
/// 첫 점(발사)과 끝 점(착지)은 제자리 (끈 점이 그 둘이면 그 점은 옮김)
/// 옮긴 뒤 선이 S자가 되면 발사·끈 점·끝만 고정하고 나머지를 한 방향 곡선으로 폄 (isOneBend, 끌기 전부터 S자면 그대로)
abstract final class TrajectoryPointReshape {
  /// points[index]를 target으로 옮긴 점 목록 (끈 점은 target 그대로)
  static List<TrajectoryPoint> move(
    List<TrajectoryPoint> points,
    int index,
    Offset target, {
    required bool isOneBend,
  }) {
    final Offset delta = target - points[index].position;
    final List<Offset> followed = <Offset>[
      for (int other = 0; other < points.length; other++)
        other == index
            ? target
            : points[other].position + delta * _weight(points, other, index),
    ];
    final Set<int> fixed = <int>{0, index, points.length - 1};
    final List<Offset> before = <Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ];
    // 끌기 전부터 S자인 선은 펴지 않음 (1px 끌기에 선 전체가 바뀜)
    final List<Offset> positions =
        isOneBend && listEquals(FollowedPath.toOneBend(before, fixed), before)
        ? FollowedPath.toOneBend(followed, fixed)
        : followed;
    return <TrajectoryPoint>[
      for (int other = 0; other < points.length; other++)
        TrajectoryPoint(time: points[other].time, position: positions[other]),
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
