import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_stretch.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_reaching_weight.dart';

/// 처음 선을 늘여 그리는 타구의 선 (그런 타구가 아니면 null)
List<TrajectoryPoint>? _toStretchedPath(BallFlight flight) {
  final double? aspectRatio =
      flight.extrapolatedTail?.original?.stretchAspectRatio;
  if (aspectRatio == null) return null;
  return TrajectoryLandingStretch.toDrawnPath(
    flight.originalFlight!,
    flight.points.last.position,
    aspectRatio: aspectRatio,
  );
}

/// 타구 > 그릴 곡선: 손댄 선 > 늘인 선 > 저장한 관측 선 + 꼬리 점 > 점으로 계산
TrajectoryCurve buildFlightCurve(BallFlight flight) {
  if (flight.shapedLine.length >= 2) {
    return TrajectoryCurve.throughTimedPath(flight.shapedLine);
  }
  final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
  final List<TrajectoryPoint>? stretched = _toStretchedPath(flight);
  if (stretched != null) return TrajectoryCurve.throughTimedPath(stretched);
  if (tail != null && tail.seenLine.length >= 2) {
    return TrajectoryCurve.throughSeenLine(
      seenLine: tail.seenLine,
      seenRatio: tail.seenRatio,
      tailStart: tail.start,
      seenPoints: <TrajectoryPoint>[
        for (final TrajectoryPoint point in flight.points)
          if (!tail.isExtrapolated(point.time)) point,
      ],
      tailPoints: <TrajectoryPoint>[
        for (final TrajectoryPoint point in flight.points)
          if (tail.isExtrapolated(point.time)) point,
      ],
    );
  }
  final TrajectoryCurve fitted = TrajectoryCurve.fromPoints(
    flight.points,
    isOutlierRejectionEnabled: flight.impactTime != null,
    isPathFollowing: flight.isPathFollowing,
    // 손으로 고친 꼬리는 2차 맞춤이 모양을 바꾸지 않게 점을 그대로 지남 (#371)
    isSmoothFollowing:
        flight.isObservedTrack ||
        flight.isHandShaped ||
        _hasHandShapedTail(flight),
  );
  // 옮긴 착지: 2차 곡선을 착지까지 당김, 그래도 모양이 틀어지면 착지까지 닿는 곡선 쪽으로 섞음
  final TrajectoryCurve base = flight.isLandingMoved
      ? fitted.pulledTo(flight.points.last.position)
      : fitted;
  final double weight = _toReachingWeight(flight, fitted);
  return weight > 0
      ? base.blendedWith(TrajectoryCurve.reachingEnd(flight.points), weight)
      : base;
}

/// 착지까지 닿는 곡선 쪽 비율 (0: 2차 곡선, 1: 닿는 곡선). 2차 곡선은 좌우 반전 불가
double _toReachingWeight(BallFlight flight, TrajectoryCurve curve) {
  if ((flight.impactTime != null && !flight.isLandingMoved) ||
      flight.points.length < 3) {
    return 0;
  }
  return TrajectoryReachingWeight.of(
    curve,
    flight.points,
    isThreePointDrag: flight.isLandingMoved && flight.points.length == 3,
  );
}

bool _hasHandShapedTail(BallFlight flight) =>
    flight.isLandingMoved &&
    flight.extrapolatedTail!.isExtrapolated(flight.points.last.time);
