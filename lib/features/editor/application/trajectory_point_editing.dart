import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point_on_line.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shaped_line.dart';

/// 점 목록 편집 계산: 같은 시각 점 교체, 화면 안으로 제한, 화면 좌표 > 저장 좌표
abstract final class TrajectoryPointEditing {
  // 같은 시각으로 보는 허용 오차 (ms)
  static const int sameTimeToleranceMilliseconds = 8;

  /// 같은 시각 점을 빼고 newPoint를 넣은 시간순 목록
  static List<TrajectoryPoint> withPointAtTime(
    List<TrajectoryPoint> points,
    TrajectoryPoint newPoint,
  ) {
    return <TrajectoryPoint>[
      for (final TrajectoryPoint point in points)
        if (!_isSameTime(point.time, newPoint.time)) point,
      newPoint,
    ]..sort((first, second) => first.time.compareTo(second.time));
  }

  /// 끈 점을 target으로. 자동 감지 타구: 그려진 선을 끈 만큼 부드럽게 휨 (#1039)
  /// 직접 찍은 타구: 그 점만
  static BallFlight withDraggedPoint(
    BallFlight flight,
    int index,
    Offset target, {
    double? videoAspectRatio,
  }) {
    final List<TrajectoryPoint> points = flight.points;
    if (flight.impactTime == null) {
      return flight.withPoints(<TrajectoryPoint>[
        ...points.take(index),
        TrajectoryPoint(time: points[index].time, position: target),
        ...points.skip(index + 1),
      ]);
    }
    return flight.bentAt(
      points[index].time,
      target - points[index].position,
      videoAspectRatio: videoAspectRatio,
    );
  }

  /// 선 위에 점 추가: 자동 감지 타구는 선을 1px도 바꾸지 않고, 비켜 누른 자리는 그 자리까지 휨
  static BallFlight withAddedPoint(
    BallFlight flight,
    TrajectoryPoint point, {
    required bool isOnShownLine,
    double? videoAspectRatio,
  }) {
    final Offset? onLine = flight.impactTime == null
        ? null
        : flight.curve.positionAt(point.time);
    if (onLine == null) {
      return flight.withPointOnLine(point, isOnShownLine: isOnShownLine);
    }
    final BallFlight added = flight
        .withPointOnLine(
          TrajectoryPoint(time: point.time, position: onLine),
          isOnShownLine: true,
        )
        .keepingLineOf(flight);
    return isOnShownLine
        ? added
        : added.bentAt(
            point.time,
            point.position - onLine,
            videoAspectRatio: videoAspectRatio,
          );
  }

  /// 착지를 옮긴 선 포함 점 삭제 (같은 시각 점을 뺌)
  static BallFlight withoutPoint(
    BallFlight flight,
    int index, {
    double? videoAspectRatio,
  }) {
    final Duration time = flight.points[index].time;
    return TrajectoryLandingBend.editBeforeLandingMove(
      flight,
      (BallFlight base) => base.withPoints(<TrajectoryPoint>[
        for (final TrajectoryPoint point in base.points)
          if (!_isSameTime(point.time, time)) point,
      ]),
      videoAspectRatio: videoAspectRatio,
    );
  }

  /// 정규화 좌표를 0..1 안으로 제한
  static Offset clampToFrame(Offset normalizedPosition) => Offset(
    normalizedPosition.dx.clamp(0.0, 1.0),
    normalizedPosition.dy.clamp(0.0, 1.0),
  );

  /// displayTime 프레임의 화면 좌표(화면 안으로 제한) > 타구의 저장 좌표 (타구 없음·카메라 움직임 없으면 그대로)
  static Offset toStoredPosition(
    BallFlight? flight,
    Offset framePosition,
    Duration displayTime,
  ) {
    final Offset clampedPosition = clampToFrame(framePosition);
    return flight?.toStoredPosition(clampedPosition, displayTime) ??
        clampedPosition;
  }

  static bool _isSameTime(Duration first, Duration second) =>
      (first - second).inMilliseconds.abs() <= sameTimeToleranceMilliseconds;
}
