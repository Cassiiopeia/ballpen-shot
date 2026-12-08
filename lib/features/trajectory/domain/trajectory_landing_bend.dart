import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 예측 꼬리 고치기 (#249, #312, #326): 착지 옮기기 3가지 + 꼬리 모양 점 옮기기, 고친 꼬리는 자동 예측이 덮지 않음(isLandingMoved)
/// 착지: 외삽 꼬리 있음 > 꼬리 휨 / 자동 감지 타구의 끝이 공중(관측 경로·오르는 끝) > 끝 뒤에 착지 꼬리 붙임 / 그 외(물리 초안·직접 찍은 끝) > 끝 점만 옮김
/// 휨: 꼬리 점은 이동량 x (꼬리 진행 비율)^2 (포물선 유지, 꼬리 시작에서 위치·기울기 연속, 점 시각 그대로). 관측 점은 바뀌지 않음
abstract final class TrajectoryLandingBend {
  // 붙이는 꼬리 점 간격 (초, 자동 외삽 꼬리와 같은 1/15초)
  static const double appendedTailPointSpacingSeconds = 1 / 15;
  // 붙이는 꼬리 길이 범위 (초): 끝 속도로 착지까지 가는 시간을 이 안으로
  static const double minimumAppendedTailSeconds = 0.2;
  static const double maximumAppendedTailSeconds = 3;
  // 끝 속도가 거의 0일 때 꼬리 길이 (초)
  static const double defaultAppendedTailSeconds = 1;
  // 끝 속도로 볼 최소 빠르기 (화면 비율/초)
  static const double minimumEndSpeedPerSecond = 0.05;

  /// 착지를 storedLanding(저장 좌표)으로 옮긴 타구 (점 2개 미만이면 그대로)
  /// latestLandingTime: 붙이는 꼬리의 착지 시각 상한 (영상 끝, null = 제한 없음), 장면 컷(visibleUntil)도 상한
  static BallFlight moveLanding(
    BallFlight flight,
    Offset storedLanding, {
    Duration? latestLandingTime,
  }) {
    if (flight.landingIndex == null) return flight;
    final TrajectoryPoint end = flight.points.last;
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    if (tail != null && tail.isExtrapolated(end.time)) {
      return _bendTail(flight, tail, storedLanding);
    }
    if (_isAutoEndInAir(flight)) {
      final BallFlight? appended = _appendTail(
        flight,
        storedLanding,
        _toLatestLandingTime(flight, latestLandingTime),
      );
      if (appended != null) return appended;
    }
    // 끝 점만 옮김 (영상 끝이라 꼬리를 붙일 시간이 없을 때도), 길이 0 꼬리로 사용자가 정한 착지 표시
    return flight.withPoints(
      <TrajectoryPoint>[
        ...flight.points.take(flight.points.length - 1),
        TrajectoryPoint(time: end.time, position: storedLanding),
      ],
      replacedTail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
      ),
    );
  }

  /// 꼬리 모양 점(꼭대기·휨, BallFlight.tailShapeIndex)을 storedTarget으로 옮긴 타구 (꼬리 안쪽 점이 아니면 그대로)
  /// 꼬리 점 이동량 = 이동량 x 가중치 (꼬리 시작 0 > 그 점 1 > 착지 0, 양쪽 smoothstep: 꼬리 시작·착지에서 기울기 0)
  static BallFlight moveTailShape(
    BallFlight flight,
    int pointIndex,
    Offset storedTarget,
  ) {
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    final List<TrajectoryPoint> points = flight.points;
    if (tail == null ||
        pointIndex >= points.length - 1 ||
        !tail.isExtrapolated(points[pointIndex].time)) {
      return flight;
    }
    final int tailSpanMicroseconds =
        (points.last.time - tail.start).inMicroseconds;
    double progressOf(TrajectoryPoint point) =>
        (point.time - tail.start).inMicroseconds / tailSpanMicroseconds;
    final double handleProgress = progressOf(points[pointIndex]);
    final Offset shift = storedTarget - points[pointIndex].position;
    return flight.withPoints(<TrajectoryPoint>[
      for (final TrajectoryPoint point in points)
        tail.isExtrapolated(point.time)
            ? TrajectoryPoint(
                time: point.time,
                position:
                    point.position +
                    shift * _shapeWeight(progressOf(point), handleProgress),
              )
            : point,
    ], replacedTail: tail.withLandingMoved());
  }

  /// 꼬리 점 휨: 착지 점 > 목표, 나머지 꼬리는 진행 비율 제곱만큼 (꼬리 길이 0이면 그대로)
  static BallFlight _bendTail(
    BallFlight flight,
    TrajectoryExtrapolatedTail tail,
    Offset storedLanding,
  ) {
    final TrajectoryPoint landing = flight.points.last;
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

  /// 자동 감지 타구의 끝이 공중인지: 관측 경로(공을 놓친 자리) 또는 끝이 오르는 중 (화면 y 감소)
  /// 직접 찍은 타구(임팩트 시각 없음)는 찍은 점 그대로 옮김
  static bool _isAutoEndInAir(BallFlight flight) {
    final List<TrajectoryPoint> points = flight.points;
    return flight.impactTime != null &&
        (flight.isObservedTrack ||
            points.last.position.dy < points[points.length - 2].position.dy);
  }

  /// 끝 점 뒤에 착지 꼬리 붙임 (붙일 시간이 모자라면 null)
  /// 시작 위치·기울기 = 끝 점·끝 속도, 끝 = 착지인 시간 2차식 (포물선)
  static BallFlight? _appendTail(
    BallFlight flight,
    Offset storedLanding,
    Duration? latestLandingTime,
  ) {
    final TrajectoryPoint end = flight.points.last;
    final TrajectoryPoint previous = flight.points[flight.points.length - 2];
    final double endStepSeconds = TrajectoryCurveFitting.toSeconds(
      end.time - previous.time,
    );
    final Offset endVelocity = endStepSeconds > 0
        ? (end.position - previous.position) / endStepSeconds
        : Offset.zero;
    final double? tailSeconds = _toAppendedTailSeconds(
      endVelocity,
      (storedLanding - end.position).distance,
      latestLandingTime == null
          ? null
          : TrajectoryCurveFitting.toSeconds(latestLandingTime - end.time),
    );
    if (tailSeconds == null) return null;
    final int stepCount = math.max(
      1,
      (tailSeconds / appendedTailPointSpacingSeconds).ceil(),
    );
    final Offset straightShift = endVelocity * tailSeconds;
    final Offset landingCorrection =
        storedLanding - end.position - straightShift;
    return flight.withPoints(
      <TrajectoryPoint>[
        ...flight.points,
        for (int step = 1; step <= stepCount; step++)
          TrajectoryPoint(
            time:
                end.time +
                Duration(
                  microseconds:
                      (tailSeconds *
                              step /
                              stepCount *
                              Duration.microsecondsPerSecond)
                          .round(),
                ),
            position: step == stepCount
                ? storedLanding
                : end.position +
                      straightShift * (step / stepCount) +
                      landingCorrection * _bendWeight(step / stepCount),
          ),
      ],
      replacedTail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
      ),
    );
  }

  /// 끝 속도·착지 거리 > 꼬리 길이 (초): 거리 / 속도를 범위 안으로, 남은 시간이 최소보다 짧으면 null
  static double? _toAppendedTailSeconds(
    Offset endVelocity,
    double landingDistance,
    double? remainingSeconds,
  ) {
    final double endSpeed = endVelocity.distance;
    final double travelSeconds = endSpeed < minimumEndSpeedPerSecond
        ? defaultAppendedTailSeconds
        : (landingDistance / endSpeed).clamp(
            minimumAppendedTailSeconds,
            maximumAppendedTailSeconds,
          );
    if (remainingSeconds == null) return travelSeconds;
    if (remainingSeconds < minimumAppendedTailSeconds) return null;
    return math.min(travelSeconds, remainingSeconds);
  }

  /// 착지 시각 상한: 영상 끝과 장면 컷 중 이른 쪽 (둘 다 없으면 null)
  static Duration? _toLatestLandingTime(
    BallFlight flight,
    Duration? latestLandingTime,
  ) {
    final Duration? visibleUntil = flight.visibleUntil;
    if (visibleUntil == null) return latestLandingTime;
    if (latestLandingTime == null) return visibleUntil;
    return visibleUntil < latestLandingTime ? visibleUntil : latestLandingTime;
  }

  /// 꼬리 진행 비율 > 꼬리 모양 점 기준 가중치 (그 점 1, 꼬리 시작·착지 0, smoothstep)
  static double _shapeWeight(double tailProgress, double handleProgress) {
    final double ratio = tailProgress <= handleProgress
        ? tailProgress / handleProgress
        : (1 - tailProgress) / (1 - handleProgress);
    final double clamped = ratio.clamp(0.0, 1.0);
    return clamped * clamped * (3 - 2 * clamped);
  }

  /// 꼬리 진행 비율(0 꼬리 시작, 1 착지) > 보정 비율 (시작 기울기 0)
  static double _bendWeight(double tailProgress) {
    final double progress = tailProgress.clamp(0.0, 1.0);
    return progress * progress;
  }
}
