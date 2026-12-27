import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';

/// 점 추가로 누른 자리 > 점을 넣을 시각
/// 선에 바짝: 선 위 자리와 그 시각 / 선 근처: 누른 자리와 가장 가까운 시각 / 선에서 멀리: 지금 장면의 시각
/// 점이 이미 있는 시각: 가까운 빈 장면, 없으면 그 점 선택
class PointAddPlacement {
  const PointAddPlacement._({
    required this.time,
    this.isOnLine = false,
    this.shownLinePosition,
    this.existingPointIndex,
  });

  final Duration time;
  // 선을 보고 누름: 그 시각으로 장면도 옮김
  final bool isOnLine;
  // 선에 바짝 누름: 누른 자리 대신 점을 놓을 선 위 화면 자리
  final Offset? shownLinePosition;
  // 빈 장면이 없어 고르기만 할 점
  final int? existingPointIndex;

  // 선 위를 눌렀다고 보는 거리 (화면 px, 선 고르기 반경): 점만 늘고 선 모양은 그대로
  static const double onLineRadius = 24;
  // 선이 그 자리를 지나야 한다고 보는 거리 (화면 px)
  static const double lineSnapRadius = 48;
  // 거리가 같다고 보는 차이 (선이 겹치거나 되돌아오는 곳)
  static const double _sameDistanceTolerance = 2;
  static const Duration _sampleStep = Duration(milliseconds: 5);
  static const Duration _minimumTimeGap = Duration(milliseconds: 8);
  // 빈 장면을 찾아 앞뒤로 살피는 장면 수
  static const int _maximumShiftFrames = 6;

  static PointAddPlacement resolve({
    required BallFlight flight,
    required Offset tapPosition,
    required Offset Function(Offset storedInFrame) toViewport,
    required Duration displayTime,
    required Duration frameStep,
  }) {
    final ({Duration time, double distance})? nearest = _findLineTime(
      flight,
      tapPosition,
      toViewport,
      displayTime,
    );
    final Duration? lineTime = nearest?.time;
    final bool isOnShownLine =
        nearest != null && nearest.distance <= onLineRadius;
    final Duration time = lineTime ?? displayTime;
    Offset? toShownLinePosition(Duration at) => isOnShownLine
        ? _toViewportOnLine(flight, at, toViewport, displayTime)
        : null;
    final Duration gap = _toLargest(frameStep ~/ 2, _minimumTimeGap);
    final int? occupiedIndex = _findHandleIndexNear(flight, time, gap);
    if (occupiedIndex == null) {
      return PointAddPlacement._(
        time: time,
        isOnLine: lineTime != null,
        shownLinePosition: toShownLinePosition(time),
      );
    }
    for (int shift = 1; shift <= _maximumShiftFrames; shift++) {
      for (final Duration candidate in <Duration>[
        time + frameStep * shift,
        time - frameStep * shift,
      ]) {
        final bool isInsideLine =
            candidate > flight.points.first.time &&
            candidate < flight.points.last.time;
        if (isInsideLine &&
            _findHandleIndexNear(flight, candidate, gap) == null) {
          return PointAddPlacement._(
            time: candidate,
            isOnLine: lineTime != null,
            shownLinePosition: toShownLinePosition(candidate),
          );
        }
      }
    }
    return PointAddPlacement._(
      time: flight.points[occupiedIndex].time,
      existingPointIndex: occupiedIndex,
    );
  }

  static Offset _toViewportOnLine(
    BallFlight flight,
    Duration time,
    Offset Function(Offset) toViewport,
    Duration displayTime,
  ) {
    final Offset stored = flight.curve.positionAt(time)!;
    return toViewport(
      flight.cameraMotion?.toFramePositions(<Offset>[
            stored,
          ], displayTime).single ??
          stored,
    );
  }

  static ({Duration time, double distance})? _findLineTime(
    BallFlight flight,
    Offset tapPosition,
    Offset Function(Offset) toViewport,
    Duration displayTime,
  ) {
    final TrajectoryCurve curve = flight.curve;
    if (curve.isEmpty) return null;
    final List<Duration> times = <Duration>[
      for (
        Duration time = curve.startTime;
        time < curve.endTime;
        time += _sampleStep
      )
        time,
      curve.endTime,
    ];
    final List<Offset> stored = <Offset>[
      for (final Duration time in times) curve.positionAt(time)!,
    ];
    final List<Offset> inFrame =
        flight.cameraMotion?.toFramePositions(stored, displayTime) ?? stored;
    final List<double> distances = <double>[
      for (final Offset position in inFrame)
        (toViewport(position) - tapPosition).distance,
    ];
    final double nearest = distances.reduce(math.min);
    if (nearest > lineSnapRadius) return null;
    Duration? best;
    for (final (int index, Duration time) in times.indexed) {
      if (distances[index] > nearest + _sameDistanceTolerance) continue;
      if (best == null ||
          (time - displayTime).abs() < (best - displayTime).abs()) {
        best = time;
      }
    }
    return (time: best!, distance: nearest);
  }

  // 손잡이가 보이는 점만 (숨은 예측 점은 새 점이 대신함)
  static int? _findHandleIndexNear(
    BallFlight flight,
    Duration time,
    Duration gap,
  ) {
    for (int index = 0; index < flight.points.length; index++) {
      if (flight.hasPointHandle(index) &&
          (flight.points[index].time - time).abs() <= gap) {
        return index;
      }
    }
    return null;
  }

  static Duration _toLargest(Duration first, Duration second) =>
      first > second ? first : second;
}
