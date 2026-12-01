import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 찍은 점: 영상 시각과 정규화 위치(0..1, 영상 기준)
@immutable
class TrajectoryPoint {
  const TrajectoryPoint({required this.time, required this.position});

  final Duration time;
  final Offset position;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryPoint &&
          other.time == time &&
          other.position == position;

  @override
  int get hashCode => Object.hash(time, position);

  @override
  String toString() => 'TrajectoryPoint($time, $position)';
}
