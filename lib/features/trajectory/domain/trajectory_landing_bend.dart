import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fall_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_projectile_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_seen_split.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_refit.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_start.dart';

/// 예측 꼬리 고치기 (#249, #312, #326, #371): 착지 옮기기 + 꼬리 모양 점 옮기기, 고친 꼬리는 자동 예측이 덮지 않음(isLandingMoved)
/// 착지: 외삽 꼬리 있음 > 다시 그림 / 자동 감지 타구의 끝이 공중이거나 예측을 지운 타구 > 끝 뒤에 착지 꼬리 붙임 / 그 외(물리 초안·직접 찍은 끝) > 끝 점만 옮김
/// 착지 쪽 모양은 TrajectoryLandingArc, 꼬리 모양 점은 TrajectoryTailArc
/// 관측 점은 바뀌지 않고, 보이던 관측 선은 꼬리에 따로 저장해 다시 계산하지 않음 (#555)
abstract final class TrajectoryLandingBend {
  // 붙이는 꼬리 점 간격 (초, 자동 외삽 꼬리와 같은 1/15초)
  static const double appendedTailPointSpacingSeconds = 1 / 15;
  // 붙이는 꼬리 길이 범위 (초)
  static const double minimumAppendedTailSeconds = 0.2;
  static const double maximumAppendedTailSeconds = 4;
  // 끝 속도로 볼 최소 빠르기 (화면 비율/초)
  static const double minimumEndSpeedPerSecond = 0.05;
  // 거리 0으로 보는 값 (화면 비율)
  static const double _minimumReach = 1e-6;

  /// 착지를 storedLanding(저장 좌표)으로 옮긴 타구 (점 2개 미만이면 그대로)
  /// latestLandingTime: 붙이는 꼬리의 착지 시각 상한 (영상 끝, null = 제한 없음), 장면 컷(visibleUntil)도 상한
  static BallFlight moveLanding(
    BallFlight flight,
    Offset storedLanding, {
    Duration? latestLandingTime,
  }) {
    if (flight.landingIndex == null) return flight;
    final TrajectoryPoint end = flight.points.last;
    if ((storedLanding - end.position).distance < _minimumReach) return flight;
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    if (tail != null && tail.isExtrapolated(end.time)) {
      final BallFlight? reshaped =
          flight.impactTime == null || flight.isPathFollowing
          ? null
          : TrajectoryTailRefit.refit(
              flight,
              tail,
              storedLanding,
              _toLatestLandingTime(flight, latestLandingTime),
            );
      if (reshaped != null) return reshaped;
    }
    if (flight.isPredictionRemoved || _isAutoEndInAir(flight)) {
      final BallFlight? appended = _appendTail(
        flight,
        storedLanding,
        _toLatestLandingTime(flight, latestLandingTime),
      );
      if (appended != null) return appended;
      // 예측을 지운 타구의 끝은 관측 점: 붙일 시간이 없으면 그대로
      if (flight.isPredictionRemoved) return flight;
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

  /// 꼬리 모양 점(BallFlight.tailShapeIndex)을 storedTarget으로 옮긴 타구 (꼬리 안쪽 점이 아니면 그대로)
  /// 오르던 꼬리: 정점이 목표 높이·가로를 따름, 내려가던 꼬리: 그 점 시각에 목표를 지남. 착지는 그대로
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
    final TrajectoryTailStart start = TrajectoryTailStart.of(flight, tail);
    final Offset landing = points.last.position;
    final TrajectoryTailArc arc = start.isRising
        ? TrajectoryTailArc.rising(
            start: start.point.position,
            direction: start.velocity,
            landing: landing,
            preferredRiseHeight: start.point.position.dy - storedTarget.dy,
            throughHorizontal: storedTarget.dx,
          )
        : TrajectoryTailArc.falling(
            start: start.point.position,
            direction: start.velocity,
            landing: landing,
            through: (
              progress: _progressOf(points[pointIndex].time, tail, points),
              position: storedTarget,
            ),
          );
    return _withArc(flight, tail, arc);
  }

  /// 꼬리 점 위치를 arc 위로 (착지 점은 arc의 착지)
  static BallFlight _withArc(
    BallFlight flight,
    TrajectoryExtrapolatedTail tail,
    TrajectoryTailArc arc,
  ) => flight.withPoints(
    <TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        tail.isExtrapolated(point.time)
            ? TrajectoryPoint(
                time: point.time,
                position: arc.positionAt(
                  _progressOf(point.time, tail, flight.points),
                ),
              )
            : point,
    ],
    replacedTail: tail.withLandingMoved(
      flight.impactTime == null || flight.isPathFollowing
          ? null
          : TrajectoryTailRefit.toSeenLine(flight, tail.start),
    ),
  );

  static double _progressOf(
    Duration time,
    TrajectoryExtrapolatedTail tail,
    List<TrajectoryPoint> points,
  ) =>
      (time - tail.start).inMicroseconds /
      (points.last.time - tail.start).inMicroseconds;

  /// 자동 감지 타구의 끝이 공중인지: 관측 경로(공을 놓친 자리) 또는 끝이 오르는 중 (화면 y 감소)
  /// 직접 찍은 타구(임팩트 시각 없음)는 찍은 점 그대로 옮김
  static bool _isAutoEndInAir(BallFlight flight) {
    final List<TrajectoryPoint> points = flight.points;
    return flight.impactTime != null &&
        (flight.isObservedTrack ||
            points.last.position.dy < points[points.length - 2].position.dy);
  }

  // 관측선을 거의 다 쓰는 착지(끝 근처 보정 0.996 등)는 관측 끝에서 포물선을 이음
  static const double _minimumProjectileSeenRatio = 0.95;

  /// 끝 점 뒤에 착지 꼬리 붙임 (붙일 시간이 모자라면 null)
  static BallFlight? _appendTail(
    BallFlight flight,
    Offset storedLanding,
    Duration? latestLandingTime,
  ) {
    final List<TrajectoryPoint> seen = flight.points;
    final TrajectoryPoint end = seen.last;
    final Offset velocity = TrajectoryTailStart.toEndVelocity(seen);
    final List<Offset> seenLine = TrajectoryTailRefit.toSeenLine(
      flight,
      end.time,
    );
    final double seenRatio = TrajectorySeenSplit.toRatio(
      seenLine,
      storedLanding,
    );
    final BallFlight? projectile = seenRatio >= _minimumProjectileSeenRatio
        ? _appendProjectileTail(
            flight,
            storedLanding,
            latestLandingTime,
            seenLine,
          )
        : null;
    if (projectile != null) return projectile;
    final ({Offset position, Offset direction}) joint =
        TrajectorySeenSplit.toJoint(
          TrajectorySeenSplit.toLine(seenLine, seenRatio),
        );
    final TrajectoryLandingArc arc = TrajectoryLandingArc.natural(
      start: joint.position,
      direction: joint.direction,
      landing: storedLanding,
    );
    final List<Offset> path = <Offset>[
      for (int step = 0; step <= TrajectoryFallTiming.probeCount; step++)
        arc.positionAt(step / TrajectoryFallTiming.probeCount),
    ];
    final List<double> seconds = TrajectoryFallTiming.toSeconds(
      path,
      velocity.distance,
    );
    double tailSeconds = seconds.last.clamp(
      minimumAppendedTailSeconds,
      maximumAppendedTailSeconds,
    );
    if (latestLandingTime != null) {
      final double remainingSeconds = TrajectoryCurveFitting.toSeconds(
        latestLandingTime - end.time,
      );
      if (remainingSeconds < minimumAppendedTailSeconds) return null;
      tailSeconds = math.min(tailSeconds, remainingSeconds);
    }
    final int stepCount = math.max(
      1,
      (tailSeconds / appendedTailPointSpacingSeconds).ceil(),
    );
    final List<TrajectoryPoint> tailPoints = TrajectoryFallTiming.toTailPoints(
      path: path,
      seconds: seconds,
      startTime: end.time,
      tailSeconds: tailSeconds,
      stepCount: stepCount,
    );
    return flight.withPoints(
      <TrajectoryPoint>[...seen, ...tailPoints],
      replacedTail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
        seenLine: seenLine,
        seenRatio: seenRatio,
      ),
    );
  }

  /// 끝 점 뒤에 관측 끝의 속도·휨을 이은 시간 기준 꼬리 붙임 (닿을 수 없거나 시간이 모자라면 null, #602)
  static BallFlight? _appendProjectileTail(
    BallFlight flight,
    Offset storedLanding,
    Duration? latestLandingTime,
    List<Offset> seenLine,
  ) {
    final TrajectoryPoint end = flight.points.last;
    final TrajectoryProjectileTail? projectile = TrajectoryProjectileTail.fit(
      observed: flight.points,
      shape: const <TrajectoryPoint>[],
      start: seenLine.last,
      landing: storedLanding,
    );
    if (projectile == null) return null;
    double tailSeconds = projectile.durationSeconds.clamp(
      minimumAppendedTailSeconds,
      maximumAppendedTailSeconds,
    );
    if (latestLandingTime != null) {
      final double remainingSeconds = TrajectoryCurveFitting.toSeconds(
        latestLandingTime - end.time,
      );
      if (remainingSeconds < minimumAppendedTailSeconds) return null;
      tailSeconds = math.min(tailSeconds, remainingSeconds);
    }
    final int stepCount = math.max(
      1,
      (tailSeconds / appendedTailPointSpacingSeconds).ceil(),
    );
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
                              Duration.microsecondsPerSecond *
                              step /
                              stepCount)
                          .round(),
                ),
            position: projectile.positionAt(step / stepCount),
          ),
      ],
      replacedTail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
        seenLine: seenLine,
      ),
    );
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
}
