import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 타구 하나의 궤적: 시간순 점 목록과 임팩트 시각. 한 영상에 여러 개 있을 수 있음
@immutable
class BallFlight {
  BallFlight({
    List<TrajectoryPoint> points = const <TrajectoryPoint>[],
    this.impactTime,
    this.isPathFollowing = false,
  }) : points = List<TrajectoryPoint>.unmodifiable(
         List<TrajectoryPoint>.of(points)..sort(
           (TrajectoryPoint first, TrajectoryPoint second) =>
               first.time.compareTo(second.time),
         ),
       );

  // JSON 키 (pointsKey는 ShotContent의 이전 형식 호환에서도 같이 씀)
  static const String pointsKey = 'points';
  static const String _impactTimeKey = 'impactTimeMicroseconds';
  static const String _isPathFollowingKey = 'isPathFollowing';

  /// 시간순 정렬 유지
  final List<TrajectoryPoint> points;

  /// 자동 감지가 찾은 임팩트 시각 (직접 찍은 궤적은 null)
  final Duration? impactTime;

  /// 점을 그대로 지나는 선 (자동 감지가 땅볼로 본 타구)
  final bool isPathFollowing;

  /// points로 만든 곡선 (처음 쓸 때 한 번 계산)
  /// 자동 감지 궤적(임팩트 시각 있음)만 곡선에서 크게 벗어난 점 제외, 직접 찍은 점은 전부 따라감
  late final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
    points,
    isOutlierRejectionEnabled: impactTime != null,
    isPathFollowing: isPathFollowing,
  );

  /// 스크러버에 표시할 시각: 임팩트 시각, 없으면 첫 점 (점도 없으면 null)
  Duration? get markerTime =>
      impactTime ?? (points.isEmpty ? null : points.first.time);

  BallFlight withPoints(List<TrajectoryPoint> replacedPoints) => BallFlight(
    points: replacedPoints,
    impactTime: impactTime,
    isPathFollowing: isPathFollowing,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    _impactTimeKey: impactTime?.inMicroseconds,
    if (isPathFollowing) _isPathFollowingKey: true,
    pointsKey: <Object?>[
      for (final TrajectoryPoint point in points) point.toJson(),
    ],
  };

  /// JSON > 타구 (객체가 아니면 null, 읽을 수 없는 점은 건너뜀)
  static BallFlight? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? pointValues = json[pointsKey];
    final Object? impactTimeValue = json[_impactTimeKey];
    return BallFlight(
      points: <TrajectoryPoint>[
        if (pointValues is List)
          for (final Object? pointValue in pointValues)
            ?TrajectoryPoint.fromJson(pointValue),
      ],
      impactTime: impactTimeValue is num && impactTimeValue.isFinite
          ? Duration(microseconds: impactTimeValue.round())
          : null,
      isPathFollowing: json[_isPathFollowingKey] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BallFlight &&
          other.impactTime == impactTime &&
          other.isPathFollowing == isPathFollowing &&
          listEquals(other.points, points);

  @override
  int get hashCode =>
      Object.hash(impactTime, isPathFollowing, Object.hashAll(points));
}
