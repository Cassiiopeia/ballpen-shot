import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';

/// 점 추가로 누른 자리 > 점을 넣을 시각
/// 선 가까이: 선 위 가장 가까운 자리의 시각 / 선에서 멀리: 지금 장면의 시각
/// 점이 이미 있는 시각: 가까운 빈 장면, 없으면 그 점 선택
class PointAddPlacement {
  const PointAddPlacement._({
    required this.time,
    this.isOnLine = false,
    this.existingPointIndex,
  });

  final Duration time;
  // 선을 보고 누름: 그 시각으로 장면도 옮김
  final bool isOnLine;
  // 빈 장면이 없어 고르기만 할 점
  final int? existingPointIndex;

  // 선을 보고 눌렀다고 보는 거리 (화면 px, 선 고르기 반경 24의 2배)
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
    final Duration? lineTime = _findLineTime(
      flight,
      tapPosition,
      toViewport,
      displayTime,
    );
    final Duration time = lineTime ?? displayTime;
    final Duration gap = _toLargest(frameStep ~/ 2, _minimumTimeGap);
    final int? occupiedIndex = _findHandleIndexNear(flight, time, gap);
    if (occupiedIndex == null) {
      return PointAddPlacement._(time: time, isOnLine: lineTime != null);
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
          );
        }
      }
    }
    return PointAddPlacement._(
      time: flight.points[occupiedIndex].time,
      existingPointIndex: occupiedIndex,
    );
  }

  static Duration? _findLineTime(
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
    return best;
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
