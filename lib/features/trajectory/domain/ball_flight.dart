import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/polyline_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_apex_turn.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_stretch.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_original_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 타구 하나의 궤적: 시간순 점 목록과 임팩트 시각. 한 영상에 여러 개 있을 수 있음
/// 카메라 움직임이 있으면 점은 그 기준 프레임 좌표, 없으면 화면 좌표 (#135)
@immutable
class BallFlight {
  BallFlight({
    List<TrajectoryPoint> points = const <TrajectoryPoint>[],
    this.impactTime,
    this.isPathFollowing = false,
    this.isObservedTrack = false,
    this.isHandShaped = false,
    this.cameraMotion,
    List<TrajectoryVirtualSpan> virtualSpans = const <TrajectoryVirtualSpan>[],
    this.visibleUntil,
    this.extrapolatedTail,
    this.targetPosition,
    this.targetDistance,
    this.carryDistance,
  }) : virtualSpans = List<TrajectoryVirtualSpan>.unmodifiable(virtualSpans),
       points = List<TrajectoryPoint>.unmodifiable(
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
  static const String _isHandShapedKey = 'isHandShaped';
  static const String _cameraMotionKey = 'cameraMotion';
  static const String _virtualSpansKey = 'virtualSpans';
  static const String _visibleUntilKey = 'visibleUntilMicroseconds';
  static const String _extrapolatedTailKey = 'extrapolatedTail';
  // 선 끝이 착지에 닿았다고 보는 거리 (화면 비율)
  static const double _landingReachTolerance = 0.005;
  // 꼭대기를 놓쳤다고 보는 거리, 여기서 _fullReachingMiss 더 벗어나면 닿는 곡선만 씀 (화면 비율)
  static const double _apexMissTolerance = 0.02;
  static const double _fullReachingMiss = 0.03;
  // 좌우가 이만큼 더 뒤집히면 닿는 곡선만 씀 (화면 비율)
  static const double _fullReversedShift = 0.08;
  static const String _targetPositionKey = 'targetPosition';
  static const String _targetDistanceKey = 'targetDistance';
  static const String _carryDistanceKey = 'carryDistance';

  /// 시간순 정렬 유지
  final List<TrajectoryPoint> points;

  /// 자동 감지가 찾은 임팩트 시각 (직접 찍은 궤적은 null)
  final Duration? impactTime;

  /// 점을 그대로 지나는 선 (자동 감지가 땅볼로 본 타구)
  final bool isPathFollowing;

  /// 점이 영상에서 잡힌 공 경로에서 고른 점 (곡선이 점을 매끄럽게 지남, 땅볼이면 땅볼 선이 우선)
  final bool isObservedTrack;

  /// 손으로 점을 끈 자동 타구 (곡선 맞춤이 끈 점을 이상점으로 버리지 않게 점을 지남, #645)
  final bool isHandShaped;

  /// 카메라 움직임 (null: 고정 카메라·분석 전·정합 실패 = 화면 고정)
  final CameraMotionTrack? cameraMotion;

  /// 추정으로 이은 가상 구간 (#177, 관측 점 구분용이고 그리기는 관측과 같음, 없으면 빈 목록 = 전부 관측)
  final List<TrajectoryVirtualSpan> virtualSpans;

  /// 이 시각부터 선·임팩트 점을 숨김 (#177 장면 컷, null = 끝까지)
  final Duration? visibleUntil;

  /// 물리 외삽 꼬리 (#249, null = 외삽 없음)
  final TrajectoryExtrapolatedTail? extrapolatedTail;

  /// 끌어 옮긴 타깃 자리 (저장 좌표, null = 착지 점)
  final Offset? targetPosition;

  /// 타깃까지 거리 (사용자 입력, null = 표시 없음)
  final FlightDistance? targetDistance;

  /// 비거리 (사용자 입력, null = 표시 없음)
  final FlightDistance? carryDistance;

  /// 끌어 옮길 수 있는 착지 점 번호: 선 끝 점 (점 2개 이상인 타구 전부, 없으면 null)
  int? get landingIndex => points.length >= 2 ? points.length - 1 : null;

  /// 타깃 자리 (저장 좌표): 옮긴 자리, 없으면 착지 점 (착지 점도 없으면 null)
  Offset? get targetStoredPosition {
    final int? landing = landingIndex;
    return targetPosition ??
        (landing == null ? null : points[landing].position);
  }

  /// 편집에서 예측 꼬리(착지·꼭대기)를 고친 타구 (자동 예측이 덮지 않음, 옮기기 전 착지 힌트 대상)
  bool get isLandingMoved => extrapolatedTail?.isLandingMoved ?? false;

  /// 사용자가 예측 구간을 지운 타구 (#371)
  bool get isPredictionRemoved =>
      extrapolatedTail?.isPredictionRemoved ?? false;

  /// 점 손잡이를 보일지 (외삽 꼬리 점은 착지만, 공이 안 보이는 구간에 앱이 정한 점은 숨김 #625)
  bool hasPointHandle(int pointIndex) =>
      !(extrapolatedTail?.isExtrapolated(points[pointIndex].time) ?? false) ||
      pointIndex == landingIndex;

  /// 가상 구간 안쪽·외삽 꼬리 점을 뺀 관측 점 (정확도 지표용)
  List<TrajectoryPoint> get observedPoints =>
      virtualSpans.isEmpty && extrapolatedTail == null
      ? points
      : <TrajectoryPoint>[
          for (final TrajectoryPoint point in points)
            if (!virtualSpans.any(
                  (TrajectoryVirtualSpan span) =>
                      span.isStrictlyInside(point.time),
                ) &&
                !(extrapolatedTail?.isExtrapolated(point.time) ?? false))
              point,
        ];

  /// points로 만든 곡선 (처음 쓸 때 한 번 계산)
  /// 자동 감지 궤적(임팩트 시각 있음)만 곡선에서 크게 벗어난 점 제외, 직접 찍었거나 점을 끈 타구는 점을 따라감
  late final TrajectoryCurve curve = _buildCurve();

  /// 착지를 옮기기 전 타구 (처음 선을 저장하지 않았으면 null)
  late final BallFlight? originalFlight = _buildOriginalFlight();

  BallFlight? _buildOriginalFlight() {
    final TrajectoryOriginalTail? original = extrapolatedTail?.original;
    if (original == null) return null;
    return withPrediction(
      points: <TrajectoryPoint>[
        for (final TrajectoryPoint point in points)
          if (!original.tail.isExtrapolated(point.time)) point,
        ...original.points,
      ],
      virtualSpans: virtualSpans,
      tail: original.tail,
    );
  }

  // 처음 선을 늘여 그리는 타구의 선 (그런 타구가 아니면 null)
  List<TrajectoryPoint>? _toStretchedPath() {
    final double? aspectRatio = extrapolatedTail?.original?.stretchAspectRatio;
    if (aspectRatio == null) return null;
    return TrajectoryLandingStretch.toDrawnPath(
      originalFlight!,
      points.last.position,
      aspectRatio: aspectRatio,
    );
  }

  // 늘인 선 > 저장한 관측 선 + 꼬리 점 > 점으로 계산
  TrajectoryCurve _buildCurve() {
    final TrajectoryExtrapolatedTail? tail = extrapolatedTail;
    final List<TrajectoryPoint>? stretched = _toStretchedPath();
    if (stretched != null) return TrajectoryCurve.throughTimedPath(stretched);
    if (tail != null && tail.seenLine.length >= 2) {
      return TrajectoryCurve.throughSeenLine(
        seenLine: tail.seenLine,
        seenRatio: tail.seenRatio,
        tailStart: tail.start,
        seenPoints: <TrajectoryPoint>[
          for (final TrajectoryPoint point in points)
            if (!tail.isExtrapolated(point.time)) point,
        ],
        tailPoints: <TrajectoryPoint>[
          for (final TrajectoryPoint point in points)
            if (tail.isExtrapolated(point.time)) point,
        ],
      );
    }
    final TrajectoryCurve fitted = TrajectoryCurve.fromPoints(
      points,
      isOutlierRejectionEnabled: impactTime != null,
      isPathFollowing: isPathFollowing,
      // 손으로 고친 꼬리는 2차 맞춤이 모양을 바꾸지 않게 점을 그대로 지남 (#371)
      isSmoothFollowing: isObservedTrack || isHandShaped || _hasHandShapedTail,
    );
    // 옮긴 착지: 2차 곡선을 착지까지 당김, 그래도 모양이 틀어지면 착지까지 닿는 곡선 쪽으로 섞음
    final TrajectoryCurve base = isLandingMoved
        ? fitted.pulledTo(points.last.position)
        : fitted;
    final double weight = _toReachingWeight(fitted);
    return weight > 0
        ? base.blendedWith(TrajectoryCurve.reachingEnd(points), weight)
        : base;
  }

  // 착지까지 닿는 곡선 쪽 비율 (0: 2차 곡선, 1: 닿는 곡선). 2차 곡선은 좌우 반전 불가
  // 대상: 좌우가 뒤집힌 착지 | 점 3개 타구에서 직접 끈 착지. 착지나 꼭대기를 크게 놓칠수록 1
  double _toReachingWeight(TrajectoryCurve curve) {
    if ((impactTime != null && !isLandingMoved) || points.length < 3) return 0;
    final List<Offset> positions = <Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ];
    final double reversedShift = TrajectoryApexTurn.toReversedShift(positions);
    final bool isPastApex = reversedShift > 0;
    final bool isThreePointDrag = isLandingMoved && points.length == 3;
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

  bool get _hasHandShapedTail =>
      isLandingMoved && extrapolatedTail!.isExtrapolated(points.last.time);

  /// 끝을 착지로 볼 수 있는지 (착지 자리·착지 효과·체공 시간 대상)
  /// 꼬리 있음: 착지까지 계산된 꼬리만. 꼬리 없음: 직접 찍은 타구(임팩트 시각 없음)·땅볼만 (#668)
  /// 자동 감지 공중 타구의 꼬리 없는 끝은 공을 놓친 자리(공중·화면 밖)라 제외
  bool get isLandingEnd =>
      extrapolatedTail?.isLandingReached ??
      (impactTime == null || isPathFollowing);

  /// 자동 예측 꼬리를 걷어 낸 타구 (#326, 사용자가 고치거나 지운 꼬리·꼬리 없음은 그대로)
  /// 꼬리 점과 꼬리 시작 뒤에 걸친 가상 구간을 뺌 (다시 예측하거나 뒤에 점을 이어 찍을 때)
  BallFlight withoutAutoTail() {
    final TrajectoryExtrapolatedTail? tail = extrapolatedTail;
    if (tail == null || tail.isLandingMoved || tail.isPredictionRemoved) {
      return this;
    }
    return withPrediction(
      points: <TrajectoryPoint>[
        for (final TrajectoryPoint point in points)
          if (!tail.isExtrapolated(point.time)) point,
      ],
      virtualSpans: <TrajectoryVirtualSpan>[
        for (final TrajectoryVirtualSpan span in virtualSpans)
          if (span.end <= tail.start) span,
      ],
      tail: null,
    );
  }

  /// 점·가상 구간·외삽 꼬리를 함께 교체 (tail null = 꼬리 없음)
  BallFlight withPrediction({
    required List<TrajectoryPoint> points,
    required List<TrajectoryVirtualSpan> virtualSpans,
    required TrajectoryExtrapolatedTail? tail,
  }) => BallFlight(
    points: points,
    impactTime: impactTime,
    isPathFollowing: isPathFollowing,
    isObservedTrack: isObservedTrack,
    isHandShaped: isHandShaped,
    cameraMotion: cameraMotion,
    virtualSpans: virtualSpans,
    visibleUntil: visibleUntil,
    extrapolatedTail: tail,
    targetPosition: targetPosition,
    targetDistance: targetDistance,
    carryDistance: carryDistance,
  );

  /// 스크러버에 표시할 시각: 임팩트 시각, 없으면 첫 점 (점도 없으면 null)
  Duration? get markerTime =>
      impactTime ?? (points.isEmpty ? null : points.first.time);

  /// 점 교체 (replacedTail: 외삽 꼬리도 바꿀 때, null이면 그대로)
  BallFlight withPoints(
    List<TrajectoryPoint> replacedPoints, {
    TrajectoryExtrapolatedTail? replacedTail,
    bool? isHandShaped,
  }) => BallFlight(
    points: replacedPoints,
    impactTime: impactTime,
    isPathFollowing: isPathFollowing,
    isObservedTrack: isObservedTrack,
    isHandShaped: isHandShaped ?? this.isHandShaped,
    cameraMotion: cameraMotion,
    virtualSpans: virtualSpans,
    visibleUntil: visibleUntil,
    // 점만 바꾸면 관측 선은 점에서 다시 계산
    extrapolatedTail: replacedTail ?? extrapolatedTail?.withoutSeenLine(),
    targetPosition: targetPosition,
    targetDistance: targetDistance,
    carryDistance: carryDistance,
  );

  /// 사용자 기록(타깃 자리·거리, 비거리) 교체 (함수가 null이면 그대로, 함수가 null을 돌려주면 지움)
  BallFlight withRecord({
    Offset? Function()? targetPosition,
    FlightDistance? Function()? targetDistance,
    FlightDistance? Function()? carryDistance,
  }) => BallFlight(
    points: points,
    impactTime: impactTime,
    isPathFollowing: isPathFollowing,
    isObservedTrack: isObservedTrack,
    isHandShaped: isHandShaped,
    cameraMotion: cameraMotion,
    virtualSpans: virtualSpans,
    visibleUntil: visibleUntil,
    extrapolatedTail: extrapolatedTail,
    targetPosition: targetPosition != null
        ? targetPosition()
        : this.targetPosition,
    targetDistance: targetDistance != null
        ? targetDistance()
        : this.targetDistance,
    carryDistance: carryDistance != null ? carryDistance() : this.carryDistance,
  );

  // 보관함 칸 그림: 첫 장면과 끝 프레임의 착지 자리가 이 거리(정규화)를 넘게 다르면 착지 링을 생략
  static const double maxThumbnailLandingShift = 0.08;

  /// 보관함 칸(첫 장면 위)에 착지 링을 그려도 되는지
  /// 카메라가 공을 따라 크게 움직였으면 첫 장면 좌표의 착지 자리는 편집 화면 끝 프레임의 자리와 달라 false
  bool get isLandingSameInThumbnail {
    final CameraMotionTrack? motion = cameraMotion;
    if (motion == null || curve.isEmpty) return true;
    final Offset landing = curve.samples.last;
    final Offset inFirstScene = motion.toFramePosition(
      landing,
      motion.samples.first.time,
    );
    final Offset inLastFrame = motion.toFramePosition(
      landing,
      motion.samples.last.time,
    );
    return (inLastFrame - inFirstScene).distance <= maxThumbnailLandingShift;
  }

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
    if (isHandShaped) _isHandShapedKey: true,
    if (cameraMotion case final CameraMotionTrack motion)
      _cameraMotionKey: motion.toJson(),
    if (virtualSpans.isNotEmpty)
      _virtualSpansKey: <Object?>[
        for (final TrajectoryVirtualSpan span in virtualSpans) span.toJson(),
      ],
    if (visibleUntil case final Duration until)
      _visibleUntilKey: until.inMicroseconds,
    if (extrapolatedTail case final TrajectoryExtrapolatedTail tail)
      _extrapolatedTailKey: tail.toJson(),
    if (targetPosition case final Offset target)
      _targetPositionKey: <double>[target.dx, target.dy],
    if (targetDistance case final FlightDistance distance)
      _targetDistanceKey: distance.toJson(),
    if (carryDistance case final FlightDistance carry)
      _carryDistanceKey: carry.toJson(),
    pointsKey: <Object?>[
      for (final TrajectoryPoint point in points) point.toJson(),
    ],
  };

  /// JSON > 타구 (객체가 아니면 null, 읽을 수 없는 점은 건너뜀)
  static BallFlight? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? pointValues = json[pointsKey];
    final Object? impactTimeValue = json[_impactTimeKey];
    final Object? visibleUntilValue = json[_visibleUntilKey];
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
      isHandShaped: json[_isHandShapedKey] == true,
      cameraMotion: CameraMotionTrack.fromJson(json[_cameraMotionKey]),
      virtualSpans: TrajectoryVirtualSpan.listFromJson(json[_virtualSpansKey]),
      visibleUntil: visibleUntilValue is num && visibleUntilValue.isFinite
          ? Duration(microseconds: visibleUntilValue.round())
          : null,
      extrapolatedTail: TrajectoryExtrapolatedTail.fromJson(
        json[_extrapolatedTailKey],
      ),
      targetPosition: _readTargetPosition(json[_targetPositionKey]),
      targetDistance: FlightDistance.fromJson(json[_targetDistanceKey]),
      carryDistance: FlightDistance.fromJson(json[_carryDistanceKey]),
    );
  }

  /// [x, y] > 타깃 자리 (숫자 2개가 아니거나 한계 밖이면 null = 착지 점)
  static Offset? _readTargetPosition(Object? json) {
    if (json is! List || json.length != 2) return null;
    final Object? horizontal = json.first;
    final Object? vertical = json.last;
    if (horizontal is! num ||
        vertical is! num ||
        !horizontal.isFinite ||
        !vertical.isFinite ||
        horizontal.abs() > TrajectoryPoint.maximumNormalizedExtent ||
        vertical.abs() > TrajectoryPoint.maximumNormalizedExtent) {
      return null;
    }
    return Offset(horizontal.toDouble(), vertical.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BallFlight &&
          other.impactTime == impactTime &&
          other.isPathFollowing == isPathFollowing &&
          other.isObservedTrack == isObservedTrack &&
          other.isHandShaped == isHandShaped &&
          other.cameraMotion == cameraMotion &&
          other.visibleUntil == visibleUntil &&
          other.extrapolatedTail == extrapolatedTail &&
          other.targetPosition == targetPosition &&
          other.targetDistance == targetDistance &&
          other.carryDistance == carryDistance &&
          listEquals(other.virtualSpans, virtualSpans) &&
          listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(
    impactTime,
    isPathFollowing,
    isObservedTrack,
    isHandShaped,
    cameraMotion,
    visibleUntil,
    extrapolatedTail,
    targetPosition,
    targetDistance,
    carryDistance,
    Object.hashAll(virtualSpans),
    Object.hashAll(points),
  );
}
