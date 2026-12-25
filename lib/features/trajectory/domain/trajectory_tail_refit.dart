import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_end.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_moved_projectile_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_polyline_length.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_projectile_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_seen_split.dart';

/// 있는 예측 꼬리를 새 착지까지 다시 풂: 관측 곡선 고정 + 착지 쪽 모양만 다시 계산 (#555)
abstract final class TrajectoryTailRefit {
  // 모양을 늘리는 배율 상한
  static const double _maximumScale = 3;
  // 거리 0으로 보는 값, 꼬리의 남은 모양을 지우는 끌기 거리 (화면 비율)
  static const double _minimumReach = 1e-6;
  static const double _keptDrag = 0.15;

  // 관측 선 표본 수 (길이 균등 간격)
  static const int _seenLineSampleCount = 96;

  /// 지금 화면에 보이는 선의 관측 구간(첫 점~end): 저장본이 있으면 그대로
  static List<Offset> toSeenLine(BallFlight flight, Duration end) {
    final List<Offset>? saved = flight.extrapolatedTail?.seenLine;
    if (saved != null && saved.length >= 2) return saved;
    final double endProgress = flight.curve.progressAt(end);
    return List<Offset>.unmodifiable(<Offset>[
      for (int index = 0; index < _seenLineSampleCount; index++)
        flight.curve.positionAtProgress(
          endProgress * index / (_seenLineSampleCount - 1),
        ),
    ]);
  }

  /// 꼬리를 새 착지까지 다시 풂: 관측 끝의 속도·휨을 이어 착지에 맞춤 (닿는 시각은 낙차로 정해지고, 곡선을 못 쓰면 거리에 비례)
  /// 직접 찍은 타구(임팩트 시각 없음)·땅볼은 끝 점만 옮김
  static LandingEnd? refit(
    BallFlight flight,
    TrajectoryExtrapolatedTail tail,
    Offset storedLanding,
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
    final List<Offset> seenLine = toSeenLine(flight, start.time);
    final bool isSaved = tail.seenLine.isNotEmpty;
    final ({Offset position, Offset direction}) joint =
        TrajectorySeenSplit.toJoint(
          TrajectorySeenSplit.toLine(seenLine, tail.seenRatio),
        );
    final double seenRatio = TrajectorySeenSplit.toRatio(
      seenLine,
      storedLanding,
    );
    final List<Offset> positions = <Offset>[
      joint.position,
      // 지금 화면에 보이는 꼬리 (맞춤 곡선은 점을 그대로 지나지 않음)
      for (final TrajectoryPoint point in tailPoints)
        isSaved
            ? point.position
            : flight.curve.positionAt(point.time) ?? point.position,
    ];
    final List<TrajectoryPoint>? projectile =
        seenRatio >= TrajectoryProjectileTail.minimumSeenRatio
        ? TrajectoryMovedProjectileTail.toTailPoints(
            observed: observed,
            tailPoints: tailPoints,
            positions: positions,
            storedLanding: storedLanding,
            dragShare: (storedLanding - positions.last).distance / _keptDrag,
          )
        : null;
    if (projectile != null) {
      return LandingEnd(
        points: projectile,
        tail: tail.withLandingMoved(seenLine, seenRatio),
      );
    }
    final Duration previousDuration = tailPoints.last.time - start.time;
    final ({List<Offset> positions, double lengthRatio}) moved = _toMovedTail(
      positions: positions,
      joint: joint,
      seenLine: seenLine,
      seenRatio: seenRatio,
      storedLanding: storedLanding,
    );
    final double tailMicroseconds = _toTailMicroseconds(
      previousDuration: previousDuration,
      lengthRatio: moved.lengthRatio,
    );
    return LandingEnd(
      points: <TrajectoryPoint>[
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
            position: moved.positions[index + 1],
          ),
      ],
      tail: tail.withLandingMoved(seenLine, seenRatio),
    );
  }

  /// 베지어로 옮긴 꼬리 위치 + 꼬리 시간 배율 (길이 비례)
  static ({List<Offset> positions, double lengthRatio}) _toMovedTail({
    required List<Offset> positions,
    required ({Offset position, Offset direction}) joint,
    required List<Offset> seenLine,
    required double seenRatio,
    required Offset storedLanding,
  }) {
    final List<Offset> movedPositions = _toMovedPositions(
      positions,
      joint.direction,
      TrajectorySeenSplit.toJoint(
        TrajectorySeenSplit.toLine(seenLine, seenRatio),
      ),
      storedLanding,
    );
    return (
      positions: movedPositions,
      lengthRatio: TrajectoryPolylineLength.toLength(positions) < _minimumReach
          ? 1
          : TrajectoryPolylineLength.toLength(movedPositions) /
                TrajectoryPolylineLength.toLength(positions),
    );
  }

  /// 지금 꼬리 모양(positions, 첫 점 = 이음새)을 storedLanding에 맞춰 옮긴 위치
  static List<Offset> _toMovedPositions(
    List<Offset> positions,
    Offset direction,
    ({Offset position, Offset direction}) movedJoint,
    Offset storedLanding,
  ) {
    final Offset start = positions.first;
    final List<double> ratios = TrajectoryPolylineLength.toRatios(positions);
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
        : math.min(
            _maximumScale,
            (storedLanding - movedJoint.position).distance / previousReach,
          );
    TrajectoryLandingArc arcTo(
      ({Offset position, Offset direction}) joint,
      Offset landing,
      double arcScale,
    ) => TrajectoryLandingArc.shaped(
      start: joint.position,
      direction: joint.direction,
      landing: landing,
      handle: fitted.handle * arcScale,
      secondOffset: fitted.secondOffset * arcScale,
    );
    final TrajectoryLandingArc previous = arcTo(
      (position: start, direction: direction),
      positions.last,
      1,
    );
    final TrajectoryLandingArc moved = arcTo(movedJoint, storedLanding, scale);
    // 맞춤이 못 담은 모양은 조금 끌 때 남기고 멀리 끌수록 지움 (제자리면 지금 선 그대로)
    final double keptShape =
        math.max(0, 1 - (storedLanding - positions.last).distance / _keptDrag) *
        math.min(1, scale);
    return <Offset>[
      movedJoint.position,
      for (int index = 1; index < positions.length - 1; index++)
        moved.positionAt(ratios[index]) +
            (positions[index] - previous.positionAt(ratios[index])) * keptShape,
      moved.landing,
    ];
  }

  /// 새 꼬리 시간 (마이크로초): 길이에 비례, 영상 끝으로 줄이지 않음 (영상 끝 뒤는 마지막 프레임에서 마저 그림)
  static double _toTailMicroseconds({
    required Duration previousDuration,
    required double lengthRatio,
  }) => math.max(
    previousDuration.inMicroseconds * lengthRatio,
    TrajectoryLandingBend.minimumAppendedTailSeconds *
        Duration.microsecondsPerSecond,
  );
}
