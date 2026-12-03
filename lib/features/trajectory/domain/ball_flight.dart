import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 타구 하나의 궤적: 시간순 점 목록과 임팩트 시각. 한 영상에 여러 개 있을 수 있음
/// 카메라 움직임이 있으면 점은 그 기준 프레임 좌표, 없으면 화면 좌표 (#135)
@immutable
class BallFlight {
  BallFlight({
    List<TrajectoryPoint> points = const <TrajectoryPoint>[],
    this.impactTime,
    this.isPathFollowing = false,
    this.isObservedTrack = false,
    this.cameraMotion,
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
  static const String _isObservedTrackKey = 'isObservedTrack';
  static const String _cameraMotionKey = 'cameraMotion';

  /// 시간순 정렬 유지
  final List<TrajectoryPoint> points;

  /// 자동 감지가 찾은 임팩트 시각 (직접 찍은 궤적은 null)
  final Duration? impactTime;

  /// 점을 그대로 지나는 선 (자동 감지가 땅볼로 본 타구)
  final bool isPathFollowing;

  /// 점이 영상에서 잡힌 공 경로에서 고른 점 (곡선이 점을 매끄럽게 지남, 땅볼이면 땅볼 선이 우선)
  final bool isObservedTrack;

  /// 카메라 움직임 (null: 고정 카메라·분석 전·정합 실패 = 화면 고정)
  final CameraMotionTrack? cameraMotion;

  /// points로 만든 곡선 (처음 쓸 때 한 번 계산)
  /// 자동 감지 궤적(임팩트 시각 있음)만 곡선에서 크게 벗어난 점 제외, 직접 찍은 점은 전부 따라감
  late final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
    points,
    isOutlierRejectionEnabled: impactTime != null,
    isPathFollowing: isPathFollowing,
    isSmoothFollowing: isObservedTrack,
  );

  /// 스크러버에 표시할 시각: 임팩트 시각, 없으면 첫 점 (점도 없으면 null)
  Duration? get markerTime =>
      impactTime ?? (points.isEmpty ? null : points.first.time);

  BallFlight withPoints(List<TrajectoryPoint> replacedPoints) => BallFlight(
    points: replacedPoints,
    impactTime: impactTime,
    isPathFollowing: isPathFollowing,
    isObservedTrack: isObservedTrack,
    cameraMotion: cameraMotion,
  );

  /// 저장 좌표(점·곡선 표본) > time 프레임의 화면 좌표
  Offset toFramePosition(Offset storedPosition, Duration time) =>
      cameraMotion?.toFramePosition(storedPosition, time) ?? storedPosition;

  /// 점 > time 프레임의 화면 좌표 점 (카메라 움직임 없으면 점 목록 그대로)
  List<TrajectoryPoint> pointsInFrameAt(Duration time) {
    final CameraMotionTrack? motion = cameraMotion;
    if (motion == null) return points;
    return <TrajectoryPoint>[
      for (final TrajectoryPoint point in points)
        TrajectoryPoint(
          time: point.time,
          position: motion.toFramePosition(point.position, time),
        ),
    ];
  }

  /// 곡선 표본 > time 프레임의 화면 좌표 (카메라 움직임 없으면 표본 그대로)
  List<Offset> curveSamplesInFrameAt(Duration time) {
    final CameraMotionTrack? motion = cameraMotion;
    if (motion == null) return curve.samples;
    return <Offset>[
      for (final Offset sample in curve.samples)
        motion.toFramePosition(sample, time),
    ];
  }

  /// time 프레임의 화면 좌표 > 저장 좌표 (직접 찍거나 옮긴 점)
  Offset toStoredPosition(Offset framePosition, Duration time) =>
      cameraMotion?.toReferencePosition(framePosition, time) ?? framePosition;

  Map<String, Object?> toJson() => <String, Object?>{
    _impactTimeKey: impactTime?.inMicroseconds,
    if (isPathFollowing) _isPathFollowingKey: true,
    if (isObservedTrack) _isObservedTrackKey: true,
    if (cameraMotion case final CameraMotionTrack motion)
      _cameraMotionKey: motion.toJson(),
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
      isObservedTrack: json[_isObservedTrackKey] == true,
      cameraMotion: CameraMotionTrack.fromJson(json[_cameraMotionKey]),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BallFlight &&
          other.impactTime == impactTime &&
          other.isPathFollowing == isPathFollowing &&
          other.isObservedTrack == isObservedTrack &&
          other.cameraMotion == cameraMotion &&
          listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(
    impactTime,
    isPathFollowing,
    isObservedTrack,
    cameraMotion,
    Object.hashAll(points),
  );
}
