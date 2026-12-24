import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point_reshape.dart';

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

  /// 끈 점을 target으로. 자동 감지 타구: 이웃 점이 따라가고 선은 S자 없이 점을 지남 (#645)
  /// 직접 찍은 타구: 그 점만, 땅볼: 점을 그대로 지나는 선이라 펴지 않음
  static BallFlight withDraggedPoint(
    BallFlight flight,
    int index,
    Offset target,
  ) {
    final List<TrajectoryPoint> points = flight.points;
    if (flight.impactTime == null) {
      return flight.withPoints(<TrajectoryPoint>[
        ...points.take(index),
        TrajectoryPoint(time: points[index].time, position: target),
        ...points.skip(index + 1),
      ]);
    }
    return flight.withPoints(
      TrajectoryPointReshape.move(
        points,
        index,
        target,
        isOneBend: !flight.isPathFollowing,
      ),
      isHandShaped: true,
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
