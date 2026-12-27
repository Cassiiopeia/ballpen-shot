import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 그려진 선 위에 점 추가: 선 모양을 지키며 관측 점을 하나 늘림
extension BallFlightPointOnLine on BallFlight {
  /// 선 위에 점 추가. 예측 구간 위라면 그 점까지를 관측으로 보고 뒤의 예측선은 남김
  BallFlight withPointOnLine(TrajectoryPoint point) {
    final TrajectoryExtrapolatedTail? tail = extrapolatedTail;
    // 그려진 선이 점이 아닌 저장한 선(관측 선, 착지 옮기기 전 선)에서 나오면 점을 그 선 위로 먼저 옮김
    final bool isDrawnFromSavedLine =
        tail != null && (tail.seenLine.length >= 2 || tail.original != null);
    final List<TrajectoryPoint> shownPoints = <TrajectoryPoint>[
      for (final TrajectoryPoint shown in points)
        // 착지 점은 사용자가 정한 자리라 그대로
        isDrawnFromSavedLine && shown != points.last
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
      replacedTail: isOnTail
          ? tail.startingAt(point.time)
          : tail?.withoutSeenLine(),
      isHandShaped: impactTime != null ? true : null,
    );
  }

  // 예측 점 간격(1/15초) 하나
  static const Duration _tailPointClearance = Duration(milliseconds: 67);
}
