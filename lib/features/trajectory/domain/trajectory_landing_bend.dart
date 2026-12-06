import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 외삽 착지 옮기기 (#249): 착지 점 > 목표 위치, 꼬리 점은 이동량 x (꼬리 진행 비율)^2
/// 시간 제곱 보정이라 포물선 모양 유지, 꼬리 시작에서 위치·기울기 연속, 점 시각 그대로 (물리 시간)
/// 관측 점(꼬리 시작 이하)은 바뀌지 않음. 여러 번 옮겨도 보정이 더해질 뿐이라 원래 꼬리 없이 계산
abstract final class TrajectoryLandingBend {
  /// 착지 점을 storedLanding(저장 좌표)으로 옮긴 타구 (옮길 착지가 없으면 그대로)
  static BallFlight moveLanding(BallFlight flight, Offset storedLanding) {
    final int? landingIndex = flight.extrapolatedLandingIndex;
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    if (landingIndex == null || tail == null) return flight;
    final TrajectoryPoint landing = flight.points[landingIndex];
    final int tailSpanMicroseconds = (landing.time - tail.start).inMicroseconds;
    if (tailSpanMicroseconds <= 0) return flight;
    final Offset landingShift = storedLanding - landing.position;
    return flight.withPoints(<TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        tail.isExtrapolated(point.time)
            ? TrajectoryPoint(
                time: point.time,
                position:
                    point.position +
                    landingShift *
                        _bendWeight(
                          (point.time - tail.start).inMicroseconds /
                              tailSpanMicroseconds,
                        ),
              )
            : point,
    ], replacedTail: tail.withLandingMoved());
  }

  /// 꼬리 진행 비율(0 꼬리 시작, 1 착지) > 보정 비율 (시작 기울기 0)
  static double _bendWeight(double tailProgress) {
    final double progress = tailProgress.clamp(0.0, 1.0);
    return progress * progress;
  }
}
