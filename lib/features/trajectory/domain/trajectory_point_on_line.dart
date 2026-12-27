import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 그려진 선 위에 점 추가: 선 모양을 지키며 관측 점을 하나 늘림
extension BallFlightPointOnLine on BallFlight {
  /// 선 위에 점 추가. 예측 구간 위라면 그 점까지를 관측으로 보고 뒤의 예측선은 남김
  /// isOnShownLine: 그려진 선 위의 점이라 저장한 선을 버리지 않고 그리는 방식도 그대로
  BallFlight withPointOnLine(
    TrajectoryPoint point, {
    required bool isOnShownLine,
  }) {
    final TrajectoryExtrapolatedTail? tail = extrapolatedTail;
    // 선을 바꾸는 점인데 저장한 선(관측 선, 착지 옮기기 전 선)에서 그리고 있으면 점을 그 선 위로 먼저 옮김
    final bool isSavedLineReplaced =
        !isOnShownLine &&
        tail != null &&
        (tail.seenLine.length >= 2 || tail.original != null);
    final List<TrajectoryPoint> shownPoints = <TrajectoryPoint>[
      for (final TrajectoryPoint shown in points)
        // 착지 점은 사용자가 정한 자리라 그대로
        isSavedLineReplaced && shown != points.last
            ? TrajectoryPoint(
                time: shown.time,
                position: curve.positionAt(shown.time) ?? shown.position,
              )
            : shown,
    ];
    final bool isOnTail = tail != null && tail.isExtrapolated(point.time);
    return withPoints(
      <TrajectoryPoint>[
        for (final TrajectoryPoint kept in shownPoints)
          if (!isOnTail || !tail.isExtrapolated(kept.time)) kept,
        point,
        // 새 점에 바짝 붙은 예측 점은 빼서 꺾임을 막음 (착지 점은 남김)
        if (isOnTail)
          for (final TrajectoryPoint kept in shownPoints)
            if (kept.time > point.time + _tailPointClearance ||
                (kept == shownPoints.last && kept.time > point.time))
              kept,
      ],
      replacedTail: switch (tail) {
        null => null,
        _ when isOnShownLine =>
          isOnTail ? tail.startingAt(point.time, isSavedLineKept: true) : tail,
        _ => isOnTail ? tail.startingAt(point.time) : tail.withoutSeenLine(),
      },
      isHandShaped: !isOnShownLine && impactTime != null ? true : null,
    );
  }

  // 예측 점 간격(1/15초) 하나
  static const Duration _tailPointClearance = Duration(milliseconds: 67);
}
