import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 찍은 점: 영상 시각과 정규화 위치 (영상 기준 0..1, 자동 초안은 화면 밖 값도 허용)
@immutable
class TrajectoryPoint {
  const TrajectoryPoint({required this.time, required this.position});

  // JSON 키
  static const String _timeMicrosecondsKey = 'timeMicroseconds';
  static const String _horizontalKey = 'x';
  static const String _verticalKey = 'y';

  // 저장·표시를 허용하는 정규화 좌표 한계 (화면 밖으로 이어지는 하강 구간용, 넘으면 깨진 값으로 봄)
  static const double maximumNormalizedExtent = 10;

  final Duration time;
  final Offset position;

  /// [x, y] > 저장 좌표 (숫자 2개가 아니거나 한계 밖이면 null)
  static Offset? offsetFromJson(Object? json) {
    if (json is! List || json.length != 2) return null;
    final Object? horizontal = json.first;
    final Object? vertical = json.last;
    if (horizontal is! num ||
        vertical is! num ||
        !horizontal.isFinite ||
        !vertical.isFinite ||
        horizontal.abs() > maximumNormalizedExtent ||
        vertical.abs() > maximumNormalizedExtent) {
      return null;
    }
    return Offset(horizontal.toDouble(), vertical.toDouble());
  }

  Map<String, Object?> toJson() => <String, Object?>{
    _timeMicrosecondsKey: time.inMicroseconds,
    _horizontalKey: position.dx,
    _verticalKey: position.dy,
  };

  /// JSON > 점 (시각·좌표가 유한한 숫자가 아니거나 한계 밖이면 null, 화면 밖 값은 그대로)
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
        !vertical.isFinite ||
        horizontal.abs() > maximumNormalizedExtent ||
        vertical.abs() > maximumNormalizedExtent) {
      return null;
    }
    return TrajectoryPoint(
      time: Duration(microseconds: timeMicroseconds.round()),
      position: Offset(horizontal.toDouble(), vertical.toDouble()),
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
