import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_end.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_original_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 처음 선을 착지에 맞춰 늘이기: 정점까지는 그대로, 정점 > 착지만 새 착지로 휨, 화면 속도는 처음 선과 같게
/// 시간 = 거리 비율이 같은 자리의 처음 속도로 새 길이를 적분 (착지를 올리면 일찍, 내리면 늦게 닿음)
abstract final class TrajectoryLandingStretch {
  // 처음 선 표본 간격 (초), 타구 직후 머리가 빠른 구간은 더 촘촘히
  static const double _sampleSeconds = 1 / 60;
  static const double _launchSampleSeconds = 1 / 480;
  static const Duration _launchSpan = Duration(milliseconds: 250);
  // 정점과 착지의 최소 높이 차 (화면 비율): 착지를 올릴 수 있는 한계
  static const double _minimumDescent = 0.01;
  // 거리 0으로 보는 값 (화면 비율)
  static const double _minimumStep = 1e-9;

  /// 처음 선을 착지에 맞춰 늘인 끝부분 (늘일 수 없으면 null), 처음 선은 꼬리에 보관
  static LandingEnd? stretch(
    BallFlight base,
    TrajectoryExtrapolatedTail tail,
    Offset storedLanding, {
    required double aspectRatio,
    required double tailPointSpacingSeconds,
  }) {
    final List<TrajectoryPoint>? path = toDrawnPath(
      base,
      storedLanding,
      aspectRatio: aspectRatio,
    );
    if (path == null) return null;
    return LandingEnd(
      points: _toTailPoints(path, tail.start, tailPointSpacingSeconds),
      tail: TrajectoryExtrapolatedTail(
        start: tail.start,
        isLandingReached: true,
        isLandingMoved: true,
        original: TrajectoryOriginalTail.of(
          base.points,
          tail,
          stretchAspectRatio: aspectRatio,
        ),
      ),
    );
  }

  /// 선 > 꼬리 시작 뒤 일정 간격의 꼬리 점 (끝 점 = 착지)
  static List<TrajectoryPoint> _toTailPoints(
    List<TrajectoryPoint> path,
    Duration tailStart,
    double spacingSeconds,
  ) {
    final Duration spacing = Duration(
      microseconds: (spacingSeconds * Duration.microsecondsPerSecond).round(),
    );
    Duration next = tailStart + spacing;
    final List<TrajectoryPoint> points = <TrajectoryPoint>[];
    for (final TrajectoryPoint point in path) {
      if (point.time < next || point == path.last) continue;
      points.add(point);
      next = point.time + spacing;
    }
    return <TrajectoryPoint>[...points, path.last];
  }

  /// original(착지를 옮기기 전 타구)의 선을 landing(저장 좌표)까지 늘인 시각별 점
  /// 착지가 정점보다 높으면 정점 바로 아래에 멈춤, 처음 선에 내려오는 구간이 없으면 null
  static List<TrajectoryPoint>? toDrawnPath(
    BallFlight original,
    Offset landing, {
    required double aspectRatio,
  }) {
    final Duration? tailStart = original.extrapolatedTail?.start;
    if (tailStart == null || aspectRatio <= 0 || original.isPathFollowing) {
      return null;
    }
    final List<TrajectoryPoint> line = _sample(original);
    final int tailIndex = line.indexWhere(
      (TrajectoryPoint point) => point.time >= tailStart,
    );
    if (tailIndex < 0 || tailIndex >= line.length - 1) return null;
    int pivot = tailIndex;
    for (int index = tailIndex + 1; index < line.length; index++) {
      if (line[index].position.dy < line[pivot].position.dy) pivot = index;
    }
    final TrajectoryPoint apex = line[pivot];
    final TrajectoryPoint end = line.last;
    final double descent = end.position.dy - apex.position.dy;
    if (descent < _minimumDescent) return null;
    // 정점에서 시작하면 낙차 비율(정점 기울기 0), 이미 내려오던 관측 끝이면 시간 비율 제곱(이음새 기울기 유지)
    final bool isApexPivot = pivot > tailIndex;
    final int spanMicroseconds = (end.time - apex.time).inMicroseconds;
    double weightOf(TrajectoryPoint point) {
      if (isApexPivot) {
        return (point.position.dy - apex.position.dy) / descent;
      }
      final double progress =
          (point.time - apex.time).inMicroseconds / spanMicroseconds;
      return progress * progress;
    }

    // 착지는 올릴 수 있는 가장 높은 자리에서 멈춤 (더 끌어도 같은 방식이 이어짐)
    final double highestShift = math.max(
      apex.position.dy + _minimumDescent - end.position.dy,
      isApexPivot
          ? double.negativeInfinity
          : _toHighestShift(line.sublist(pivot), weightOf),
    );
    final Offset shift = Offset(
      landing.dx - end.position.dx,
      math.max(landing.dy - end.position.dy, highestShift),
    );
    // 가로 이동 비율: 정점에서 시작하면 낙차의 제곱근 쪽 (정점이 둥글고 착지로 갈수록 가파름, #1006)
    // 낙차에 비례시키면 곧게 뜬 타구는 가로가 높이를 따라가 정점 > 착지가 직선
    double sidewaysWeightOf(TrajectoryPoint point) {
      final double weight = weightOf(point);
      return isApexPivot ? _toSidewaysWeight(weight) : weight;
    }

    final List<Offset> positions = <Offset>[
      line[pivot].position,
      for (int index = pivot + 1; index < line.length; index++)
        line[index].position +
            Offset(
              shift.dx * sidewaysWeightOf(line[index]),
              shift.dy * weightOf(line[index]),
            ),
    ];
    positions.last = end.position + shift;
    return <TrajectoryPoint>[
      ...line.sublist(0, pivot),
      ..._retime(line.sublist(pivot), positions, aspectRatio),
    ];
  }

  /// 낙차 비율(0 정점, 1 착지) > 가로 이동 비율: u² (3 - 2u), u = 낙차 비율의 제곱근(낙하 시간)
  /// 양 끝 기울기 0: 정점은 원래 선에서 이어지고 착지 직전 낙하 방향 유지
  static double _toSidewaysWeight(double descentRatio) {
    if (descentRatio <= 0 || descentRatio >= 1) return descentRatio;
    final double fallProgress = math.sqrt(descentRatio);
    return fallProgress * fallProgress * (3 - 2 * fallProgress);
  }

  /// 내려오는 선에 올림을 더해도 다시 올라가지 않는 가장 큰 올림 (음수, 화면 y)
  static double _toHighestShift(
    List<TrajectoryPoint> falling,
    double Function(TrajectoryPoint point) weightOf,
  ) {
    double highest = double.negativeInfinity;
    for (int index = 1; index < falling.length; index++) {
      final double drop =
          falling[index].position.dy - falling[index - 1].position.dy;
      final double weightGain =
          weightOf(falling[index]) - weightOf(falling[index - 1]);
      if (drop > 0 && weightGain > 0) {
        highest = math.max(highest, -drop / weightGain);
      }
    }
    return highest;
  }

  /// 새 위치들에 시각 붙임: 거리 비율이 같은 자리의 처음 속도를 그대로, 걸리는 시간은 길이에 비례
  static List<TrajectoryPoint> _retime(
    List<TrajectoryPoint> original,
    List<Offset> positions,
    double aspectRatio,
  ) {
    final List<double> originalLengths = _toLengths(<Offset>[
      for (final TrajectoryPoint point in original) point.position,
    ], aspectRatio);
    final List<double> lengths = _toLengths(positions, aspectRatio);
    final int start = original.first.time.inMicroseconds;
    final double stretch = originalLengths.last < _minimumStep
        ? 1
        : lengths.last / originalLengths.last;
    final List<TrajectoryPoint> timed = <TrajectoryPoint>[
      TrajectoryPoint(time: original.first.time, position: positions.first),
    ];
    int probe = 1;
    for (int index = 1; index < positions.length; index++) {
      // 처음 선에서 거리 비율이 같은 자리의 시각
      final double wanted =
          originalLengths.last *
          (lengths.last < _minimumStep ? 0 : lengths[index] / lengths.last);
      while (probe < originalLengths.length - 1 &&
          originalLengths[probe] < wanted) {
        probe++;
      }
      final double span = originalLengths[probe] - originalLengths[probe - 1];
      final double share = span < _minimumStep
          ? 1
          : ((wanted - originalLengths[probe - 1]) / span).clamp(0.0, 1.0);
      final int originalAt =
          original[probe - 1].time.inMicroseconds +
          ((original[probe].time - original[probe - 1].time).inMicroseconds *
                  share)
              .round();
      timed.add(
        TrajectoryPoint(
          time: Duration(
            microseconds: math.max(
              timed.last.time.inMicroseconds + 1,
              start + ((originalAt - start) * stretch).round(),
            ),
          ),
          position: positions[index],
        ),
      );
    }
    return timed;
  }

  // 첫 점부터의 누적 화면 길이 (세로 화면 비율 단위)
  static List<double> _toLengths(List<Offset> positions, double aspectRatio) {
    final List<double> lengths = <double>[0];
    for (int index = 1; index < positions.length; index++) {
      final Offset delta = positions[index] - positions[index - 1];
      lengths.add(
        lengths.last + Offset(delta.dx * aspectRatio, delta.dy).distance,
      );
    }
    return lengths;
  }

  /// 그려지는 선의 시각별 표본 (끝 시각 포함)
  static List<TrajectoryPoint> _sample(BallFlight flight) {
    final Duration start = flight.curve.startTime;
    final Duration end = flight.curve.endTime;
    final int fineStep = (_launchSampleSeconds * Duration.microsecondsPerSecond)
        .round();
    final int step = (_sampleSeconds * Duration.microsecondsPerSecond).round();
    final Duration launchEnd = start + _launchSpan;
    return <TrajectoryPoint>[
      for (
        int at = start.inMicroseconds;
        at < end.inMicroseconds;
        at += at < launchEnd.inMicroseconds ? fineStep : step
      )
        TrajectoryPoint(
          time: Duration(microseconds: at),
          position: flight.curve.positionAt(Duration(microseconds: at))!,
        ),
      TrajectoryPoint(time: end, position: flight.curve.positionAt(end)!),
    ];
  }
}
