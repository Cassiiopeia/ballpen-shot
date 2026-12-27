import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fall_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_end.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_stretch.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_original_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_projectile_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_seen_split.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_refit.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_shape_rule.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_start.dart';

/// 관측 끝 뒤 storedLanding까지 물리 꼬리 점 (끝 점 = storedLanding), 못 만들면 null (편집 쪽이 3D 탄도로 주입, #625)
typedef PhysicalLandingTailBuilder =
    List<TrajectoryPoint>? Function(BallFlight flight, Offset storedLanding);

/// 예측 꼬리 고치기: 착지 옮기기 (닿은 꼬리는 처음 선 늘임 / 그 외 물리 꼬리 > 2D 꼬리 > 끝 점만)
/// 관측 점·보이던 관측 선은 그대로, 고친 꼬리는 자동 예측이 덮지 않음 (#555, #625)
abstract final class TrajectoryLandingBend {
  // 붙이는 꼬리 점 간격 (초, 자동 외삽 꼬리와 같은 1/15초)
  static const double appendedTailPointSpacingSeconds = 1 / 15;
  // 붙이는 꼬리 길이 범위 (초)
  static const double minimumAppendedTailSeconds = 0.2;
  static const double maximumAppendedTailSeconds = 4;
  // 끝 속도로 볼 최소 빠르기 (화면 비율/초)
  static const double minimumEndSpeedPerSecond = 0.05;
  // 관측 경로로 보는 최소 점 수 (2개면 시작과 사용자가 찍은 착지뿐)
  static const int _minimumSeenPathPoints = 3;
  // 처음 착지에서 이 거리 안이면 처음 선 그대로 (화면 비율)
  static const double _snapDistance = 0.002;

  /// 착지를 storedLanding(저장 좌표)으로 옮긴 타구 (점 2개 미만이면 그대로)
  /// videoAspectRatio: 영상 가로/세로 (null = 처음 선을 늘이지 않음)
  /// 처음 꼬리가 없는 타구의 꼬리는 물리 꼬리(buildPhysicalTail, 3D 탄도 다시 맞춤)가 먼저, 없거나 못 만들면 2D 꼬리
  /// 꼬리 시간은 영상 끝·장면 컷으로 줄이지 않음 (영상 끝 뒤는 마지막 프레임에서 마저 그림, TrajectoryOverrun)
  static BallFlight moveLanding(
    BallFlight flight,
    Offset storedLanding, {
    PhysicalLandingTailBuilder? buildPhysicalTail,
    double? videoAspectRatio,
  }) {
    if (flight.landingIndex == null) return flight;
    // 늘 처음 선에서 다시 계산해 여러 번 옮겨도 쌓이지 않음
    final BallFlight base = _toBeforeLandingMove(flight);
    final TrajectoryPoint end = base.points.last;
    if ((storedLanding - end.position).distance < _snapDistance) return base;
    final TrajectoryExtrapolatedTail? tail = base.extrapolatedTail;
    final bool hasTail = tail != null && tail.isExtrapolated(end.time);
    if (hasTail && tail.isLandingReached && videoAspectRatio != null) {
      final LandingEnd? stretched = TrajectoryLandingStretch.stretch(
        base,
        tail,
        storedLanding,
        aspectRatio: videoAspectRatio,
        tailPointSpacingSeconds: appendedTailPointSpacingSeconds,
      );
      if (stretched != null) {
        return TrajectoryLandingJoin.join(base, stretched);
      }
    }
    final LandingEnd? redrawn = _redraw(
      base,
      storedLanding,
      // 처음 선이 있는 타구는 끄는 동안 늦게 온 3D 결과로 바뀌지 않게 2D 꼬리만
      buildPhysicalTail: hasTail ? null : buildPhysicalTail,
    );
    // 예측을 지운 타구의 끝은 관측 점: 꼬리를 붙일 시간이 없으면 그대로
    if (redrawn == null && base.isPredictionRemoved) return base;
    final LandingEnd moved = redrawn ?? _toMovedEnd(base, storedLanding);
    return TrajectoryLandingJoin.join(
      base,
      hasTail
          ? _keepOriginal(moved, base, tail)
          : redrawn != null
          ? LandingEnd(
              points: moved.points,
              tail: moved.tail.asAppended(
                isAfterRemoval: base.isPredictionRemoved,
              ),
            )
          : moved,
      isEndMovable: redrawn == null,
    );
  }

  /// 착지를 옮긴 선의 점 편집: 처음 선에 편집 > 같은 착지로 다시 옮김 (옮기지 않은 선은 그대로 편집)
  /// 옮긴 선의 점에서 바로 계산하면 1px 끌기에도 선 모양이 바뀜 (#1030)
  static BallFlight editBeforeLandingMove(
    BallFlight flight,
    BallFlight Function(BallFlight base) edit, {
    double? videoAspectRatio,
  }) {
    if (!flight.isLandingMoved) return edit(flight);
    return moveLanding(
      edit(_toBeforeLandingMove(flight)),
      flight.points.last.position,
      videoAspectRatio:
          flight.extrapolatedTail?.original?.stretchAspectRatio ??
          videoAspectRatio,
    );
  }

  /// 착지를 옮기기 전 타구: 저장한 처음 선 > 덧붙인 꼬리를 뗀 타구
  static BallFlight _toBeforeLandingMove(BallFlight flight) =>
      flight.originalFlight ?? _toTailless(flight);

  /// 처음 꼬리 없이 덧붙인 꼬리를 뗀 타구 (그런 타구가 아니면 그대로, #648)
  /// 덧붙인 꼬리를 다시 늘이면 고리가 정점 훨씬 아래에서 멈춤
  static BallFlight _toTailless(BallFlight flight) {
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    if (tail == null || !tail.isAppended) return flight;
    final BallFlight tailless = flight.withPrediction(
      points: <TrajectoryPoint>[
        for (final TrajectoryPoint point in flight.points)
          if (!tail.isExtrapolated(point.time)) point,
      ],
      virtualSpans: flight.virtualSpans,
      tail: null,
    );
    if (!tail.isAppendedAfterRemoval) return tailless;
    // 지운 예측 표시 되살림
    return tailless.withPrediction(
      points: tailless.points,
      virtualSpans: tailless.virtualSpans,
      tail: TrajectoryExtrapolatedTail(
        start: tailless.points.last.time,
        isLandingReached: false,
        isPredictionRemoved: true,
      ),
    );
  }

  /// 다른 방식으로 그린 꼬리에도 처음 선을 남겨 되돌리면 처음 선
  static LandingEnd _keepOriginal(
    LandingEnd drawn,
    BallFlight base,
    TrajectoryExtrapolatedTail tail,
  ) => LandingEnd(
    points: drawn.points,
    tail: drawn.tail.withOriginal(TrajectoryOriginalTail.of(base.points, tail)),
  );

  /// 처음 선을 늘일 수 없는 타구의 꼬리 다시 그리기: 물리 꼬리 > 2D 꼬리 (못 그리면 null)
  static LandingEnd? _redraw(
    BallFlight flight,
    Offset storedLanding, {
    required PhysicalLandingTailBuilder? buildPhysicalTail,
  }) {
    final TrajectoryPoint end = flight.points.last;
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    final bool hasTail = tail != null && tail.isExtrapolated(end.time);
    final bool isTailRedrawn =
        hasTail || flight.isPredictionRemoved || _isAutoEndInAir(flight);
    if (isTailRedrawn && buildPhysicalTail != null) {
      final LandingEnd? physical = _withPhysicalTail(
        flight,
        storedLanding,
        buildPhysicalTail,
      );
      if (physical != null) return physical;
    }
    if (hasTail) {
      final LandingEnd? reshaped =
          flight.impactTime == null || flight.isPathFollowing
          ? null
          : TrajectoryTailRefit.refit(flight, tail, storedLanding);
      if (reshaped != null) return reshaped;
    }
    if (flight.isPredictionRemoved || _isAutoEndInAir(flight)) {
      return _appendTail(flight, storedLanding);
    }
    return null;
  }

  /// 끝 점만 옮김 (꼬리를 붙일 수 없을 때도), 길이 0 꼬리로 사용자가 정한 착지 표시
  static LandingEnd _toMovedEnd(BallFlight flight, Offset storedLanding) {
    final TrajectoryPoint end = flight.points.last;
    return LandingEnd(
      points: <TrajectoryPoint>[
        // 고정 구간 뒤에 남는 예측 점
        ...flight.points
            .take(flight.points.length - 1)
            .skip(TrajectoryLandingJoin.observedCountOf(flight)),
        TrajectoryPoint(time: end.time, position: storedLanding),
      ],
      tail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
      ),
    );
  }

  /// 관측 점 뒤에 물리 꼬리를 붙인 타구 (만들 수 없으면 null, #625)
  /// 보이던 관측 선은 꼬리에 저장해 그대로 그림 (착지를 옮겨도 상승 선은 움직이지 않음)
  static LandingEnd? _withPhysicalTail(
    BallFlight flight,
    Offset storedLanding,
    PhysicalLandingTailBuilder buildPhysicalTail,
  ) {
    final TrajectoryExtrapolatedTail? tail = flight.extrapolatedTail;
    final List<TrajectoryPoint> seen = <TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        if (tail == null || !tail.isExtrapolated(point.time)) point,
    ];
    if (seen.length < 2) return null;
    final List<TrajectoryPoint>? tailPoints = buildPhysicalTail(
      flight,
      storedLanding,
    );
    if (tailPoints == null) return null;
    final Duration start = seen.last.time;
    final LandingEnd physical = LandingEnd(
      points: tailPoints,
      tail: TrajectoryExtrapolatedTail(
        start: start,
        isLandingReached: true,
        isLandingMoved: true,
        seenLine: TrajectoryTailRefit.toSeenLine(flight, start),
      ),
    );
    // 모양 규칙을 어기면 버림 (호출부가 2D 꼬리)
    final BallFlight moved = TrajectoryLandingJoin.join(flight, physical);
    return TrajectoryTailShapeRule.isAcceptable(moved, seen) ? physical : null;
  }

  /// 자동 감지 타구의 끝이 공중인지: 관측 경로(공을 놓친 자리) 또는 끝이 오르는 중 (화면 y 감소)
  /// 직접 찍은 타구(임팩트 시각 없음)와 점 2개(시작·착지)는 찍은 점 그대로 옮김 (#653)
  static bool _isAutoEndInAir(BallFlight flight) {
    final List<TrajectoryPoint> points = flight.points;
    return flight.impactTime != null &&
        points.length >= _minimumSeenPathPoints &&
        (flight.isObservedTrack ||
            points.last.position.dy < points[points.length - 2].position.dy);
  }

  /// 끝 점 뒤에 착지 꼬리 붙임 (닿을 수 없으면 null)
  static LandingEnd? _appendTail(BallFlight flight, Offset storedLanding) {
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
    final LandingEnd? projectile =
        seenRatio >= TrajectoryProjectileTail.minimumSeenRatio
        ? _appendProjectileTail(flight, storedLanding, seenLine)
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
    final double tailSeconds = seconds.last.clamp(
      minimumAppendedTailSeconds,
      maximumAppendedTailSeconds,
    );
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
    return LandingEnd(
      points: <TrajectoryPoint>[
        ...seen.skip(TrajectoryLandingJoin.observedCountOf(flight)),
        ...tailPoints,
      ],
      tail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
        seenLine: seenLine,
        seenRatio: seenRatio,
      ),
    );
  }

  /// 끝 점 뒤에 관측 끝의 속도·휨을 이은 시간 기준 꼬리 붙임 (닿을 수 없으면 null, #602)
  static LandingEnd? _appendProjectileTail(
    BallFlight flight,
    Offset storedLanding,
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
    final double tailSeconds = projectile.durationSeconds.clamp(
      minimumAppendedTailSeconds,
      maximumAppendedTailSeconds,
    );
    final int stepCount = math.max(
      1,
      (tailSeconds / appendedTailPointSpacingSeconds).ceil(),
    );
    return LandingEnd(
      points: <TrajectoryPoint>[
        ...flight.points.skip(TrajectoryLandingJoin.observedCountOf(flight)),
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
      tail: TrajectoryExtrapolatedTail(
        start: end.time,
        isLandingReached: true,
        isLandingMoved: true,
        seenLine: seenLine,
      ),
    );
  }
}
