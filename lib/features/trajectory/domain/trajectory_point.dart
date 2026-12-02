import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 찍은 점: 영상 시각과 정규화 위치(0..1, 영상 기준)
@immutable
class TrajectoryPoint {
  const TrajectoryPoint({required this.time, required this.position});

  // JSON 키
  static const String _timeMicrosecondsKey = 'timeMicroseconds';
  static const String _horizontalKey = 'x';
  static const String _verticalKey = 'y';

  final Duration time;
  final Offset position;

  Map<String, Object?> toJson() => <String, Object?>{
    _timeMicrosecondsKey: time.inMicroseconds,
    _horizontalKey: position.dx,
    _verticalKey: position.dy,
  };

  /// JSON > 점 (시각·좌표가 유한한 숫자가 아니면 null, 좌표는 0..1로 제한)
  static TrajectoryPoint? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? timeMicroseconds = json[_timeMicrosecondsKey];
    final Object? horizontal = json[_horizontalKey];
    final Object? vertical = json[_verticalKey];
    if (timeMicroseconds is! num ||
        horizontal is! num ||
        vertical is! num ||
        !timeMicroseconds.isFinite ||
        !horizontal.isFinite ||
        !vertical.isFinite) {
      return null;
    }
    return TrajectoryPoint(
      time: Duration(microseconds: timeMicroseconds.round()),
      position: Offset(
        clampDouble(horizontal.toDouble(), 0, 1),
        clampDouble(vertical.toDouble(), 0, 1),
      ),
    );
  }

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
