import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 있는 예측 꼬리를 새 착지까지 다시 풂: 관측 곡선 고정 + 착지 쪽 모양만 다시 계산 (#555)
abstract final class TrajectoryTailRefit {
  // 시작 방향을 재는 곡선 끝 표본 칸 수
  static const int _directionSampleSpan = 4;
  // 거리 0으로 보는 값, 꼬리의 남은 모양을 지우는 끌기 거리 (화면 비율)
  static const double _minimumReach = 1e-6;
  static const double _keptDrag = 0.15;

  /// 맞춤 곡선 타구: 점을 지금 보이는 선 위로 옮겨 따라가게 함 (꼬리를 고쳐도 관측 구간 선이 그대로)
  static BallFlight toSeenFlight(BallFlight flight) {
    if (flight.isObservedTrack) return flight;
    return flight.withPoints(<TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        TrajectoryPoint(
          time: point.time,
          position: flight.curve.positionAt(point.time) ?? point.position,
        ),
    ], isObservedTrack: true);
  }

  /// 꼬리를 새 착지까지 다시 풂: 지금 모양을 착지에 맞춰 옮기고 속도는 유지 (멀면 늦게, 가까우면 일찍 닿음)
  /// 직접 찍은 타구(임팩트 시각 없음)·땅볼은 끝 점만 옮김
  static BallFlight? refit(
    BallFlight flight,
    TrajectoryExtrapolatedTail tail,
    Offset storedLanding,
    Duration? latest,
  ) {
    final List<TrajectoryPoint> observed = <TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        if (!tail.isExtrapolated(point.time)) point,
    ];
    if (observed.length < 2) return null;
    final List<TrajectoryPoint> tailPoints = flight.points.sublist(
      observed.length,
    );
    final TrajectoryPoint start = observed.last;
    final ({Offset position, Offset direction}) joint = toJoint(
      observed,
      flight,
    );
    final Offset direction = joint.direction;
    final List<Offset> positions = <Offset>[
      joint.position,
      for (final TrajectoryPoint point in tailPoints) point.position,
    ];
    final List<Offset> movedPositions = _toMovedPositions(
      positions,
      direction,
      storedLanding,
    );
    final Duration previousDuration = tailPoints.last.time - start.time;
    final double tailMicroseconds = _toTailMicroseconds(
      previousDuration: previousDuration,
      lengthRatio: toLength(positions) < _minimumReach
          ? 1
          : toLength(movedPositions) / toLength(positions),
      latestDuration: latest == null ? null : latest - start.time,
    );
    return flight.withPoints(<TrajectoryPoint>[
      ...observed,
      for (int index = 0; index < tailPoints.length; index++)
        TrajectoryPoint(
          time:
              start.time +
              Duration(
                microseconds:
                    (tailMicroseconds *
                            (tailPoints[index].time - start.time)
                                .inMicroseconds /
                            previousDuration.inMicroseconds)
                        .round(),
              ),
          position: movedPositions[index + 1],
        ),
    ], replacedTail: tail.withLandingMoved());
  }

  /// 지금 꼬리 모양(positions, 첫 점 = 이음새)을 storedLanding에 맞춰 옮긴 위치
  static List<Offset> _toMovedPositions(
    List<Offset> positions,
    Offset direction,
    Offset storedLanding,
  ) {
    final Offset start = positions.first;
    final List<double> ratios = _toLengthRatios(positions);
    final ({double handle, Offset secondOffset}) fitted =
        TrajectoryLandingArc.fit(
          start: start,
          direction: direction,
          positions: positions,
          ratios: ratios,
        );
    final double previousReach = (positions.last - start).distance;
    final double scale = previousReach < _minimumReach
        ? 1
        : (storedLanding - start).distance / previousReach;
    TrajectoryLandingArc arcTo(Offset landing, double arcScale) =>
        TrajectoryLandingArc.shaped(
          start: start,
          direction: direction,
          landing: landing,
          handle: fitted.handle * arcScale,
          secondOffset: fitted.secondOffset * arcScale,
        );
    final TrajectoryLandingArc previous = arcTo(positions.last, 1);
    final TrajectoryLandingArc moved = arcTo(storedLanding, scale);
    // 맞춤이 못 담은 모양은 조금 끌 때 남기고 멀리 끌수록 지움 (제자리면 지금 선 그대로)
    final double keptShape =
        math.max(0, 1 - (storedLanding - positions.last).distance / _keptDrag) *
        math.min(1, scale);
    return <Offset>[
      start,
      for (int index = 1; index < positions.length - 1; index++)
        moved.positionAt(ratios[index]) +
            (positions[index] - previous.positionAt(ratios[index])) * keptShape,
      moved.landing,
    ];
  }

  /// 새 꼬리 시간 (마이크로초): 길이에 비례, 영상 끝을 넘기지 않되 지금 착지 시각보다 앞당기지는 않음
  static double _toTailMicroseconds({
    required Duration previousDuration,
    required double lengthRatio,
    required Duration? latestDuration,
  }) {
    final double wanted = math.max(
      previousDuration.inMicroseconds * lengthRatio,
      TrajectoryLandingBend.minimumAppendedTailSeconds *
          Duration.microsecondsPerSecond,
    );
    if (latestDuration == null) return wanted;
    return math.min(
      wanted,
      math
          .max(latestDuration.inMicroseconds, previousDuration.inMicroseconds)
          .toDouble(),
    );
  }

  /// 관측 곡선의 끝 자리와 진행 방향 (단위 벡터, 멈춰 있으면 아래)
  static ({Offset position, Offset direction}) toJoint(
    List<TrajectoryPoint> observed,
    BallFlight flight,
  ) {
    final List<Offset> samples = flight.toObservedCurve(observed).samples;
    final Offset step =
        samples.last -
        samples[math.max(0, samples.length - 1 - _directionSampleSpan)];
    return (
      position: samples.last,
      direction: step.distance < _minimumReach
          ? const Offset(0, 1)
          : step / step.distance,
    );
  }

  static double toLength(List<Offset> positions) {
    double length = 0;
    for (int index = 1; index < positions.length; index++) {
      length += (positions[index] - positions[index - 1]).distance;
    }
    return length;
  }

  /// 점별 누적 길이 비율 (0..1)
  static List<double> _toLengthRatios(List<Offset> positions) {
    final double total = toLength(positions);
    double length = 0;
    return <double>[
      for (int index = 0; index < positions.length; index++)
        total <= 0
            ? index / (positions.length - 1)
            : (length += index == 0
                      ? 0
                      : (positions[index] - positions[index - 1]).distance) /
                  total,
    ];
  }
}
