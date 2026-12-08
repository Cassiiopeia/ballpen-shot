import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 예측 구간 지우기·되살리기 (#371): 예측 점 하나를 지우면 꼬리 전체, 지운 표시는 저장되고 자동 완성이 다시 그리지 않음
abstract final class TrajectoryPredictionRemoval {
  /// 그 점을 지우는 것이 예측 구간을 지우는 것인지
  static bool isPredictionPoint(BallFlight flight, int pointIndex) =>
      flight.extrapolatedTail?.isExtrapolated(flight.points[pointIndex].time) ??
      false;

  /// 관측 점만 남기고 지운 표시 (착지 없는 선)
  static BallFlight remove(BallFlight flight) {
    final TrajectoryExtrapolatedTail tail = flight.extrapolatedTail!;
    return flight.withPrediction(
      points: <TrajectoryPoint>[
        for (final TrajectoryPoint point in flight.points)
          if (!tail.isExtrapolated(point.time)) point,
      ],
      virtualSpans: <TrajectoryVirtualSpan>[
        for (final TrajectoryVirtualSpan span in flight.virtualSpans)
          if (span.end <= tail.start) span,
      ],
      tail: TrajectoryExtrapolatedTail(
        start: tail.start,
        isLandingReached: false,
        isPredictionRemoved: true,
      ),
    );
  }

  /// 지운 타구 > 되살린 타구
  /// 자동 결과(original)의 관측 점이 같고 꼬리가 있으면 그 꼬리를 바로, 아니면 표시만 지움 (자동 완성이 다시 예측)
  static BallFlight restore(BallFlight flight, BallFlight? original) {
    final bool hasMatchingTail =
        original?.extrapolatedTail != null &&
        !original!.isPredictionRemoved &&
        listEquals(original.observedPoints, flight.points);
    return flight.withPrediction(
      points: hasMatchingTail ? original.points : flight.points,
      virtualSpans: hasMatchingTail
          ? original.virtualSpans
          : flight.virtualSpans,
      tail: hasMatchingTail ? original.extrapolatedTail : null,
    );
  }
}
