import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_polyline_length.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_projectile_tail.dart';

/// 옮긴 착지까지의 2D 중력 꼬리 점: 관측 끝 속도·휨 잇기 > 지금 꼬리의 남은 모양 더하기 > 시간 기준 표본 (#602, #625)
/// 남은 모양은 길이 비율로 맞춤 (지금 꼬리와 새 꼬리의 하강 시간이 달라도 정점이 밀리지 않게)
abstract final class TrajectoryMovedProjectileTail {
  // 지금 꼬리 점 시각을 그대로 쓰는 남은 모양 비율 하한 (아래면 1/15초 간격으로 다시 찍음)
  static const double _minimumKeptShapeForSameSamples = 0.9;
  // 꼬리 곡선을 길이 비율로 재는 표본 수
  static const int _pathSampleCount = 64;

  /// 끝 점 = 착지인 꼬리 점, 맞출 수 없으면 null
  /// positions: 이음새 + 지금 꼬리 점 위치, dragShare: 끌기 거리 / 남은 모양을 다 지우는 거리
  static List<TrajectoryPoint>? toTailPoints({
    required List<TrajectoryPoint> observed,
    required List<TrajectoryPoint> tailPoints,
    required List<Offset> positions,
    required Offset storedLanding,
    required double dragShare,
  }) {
    final Duration startTime = observed.last.time;
    final TrajectoryProjectileTail? moved = TrajectoryProjectileTail.fit(
      observed: observed,
      shape: tailPoints,
      start: positions.first,
      landing: storedLanding,
    );
    final TrajectoryProjectileTail? previous = TrajectoryProjectileTail.fit(
      observed: observed,
      shape: tailPoints,
      start: positions.first,
      landing: positions.last,
    );
    if (moved == null || previous == null) return null;
    final _KeptTailShape kept = _KeptTailShape.of(
      startTime: startTime,
      tailPoints: tailPoints,
      positions: positions,
      previous: previous,
      // 제곱으로 빨리 지움
      keptShare: math.pow(math.max(0, 1 - dragShare), 2).toDouble(),
    );
    // 꼬리 시간도 남은 모양만큼 지금 꼬리 시간에 가깝게 (조금 끌면 조금 변함)
    final double durationSeconds = lerpDouble(
      moved.durationSeconds,
      kept.durationSeconds,
      kept.share,
    )!;
    final _ProgressLengthTable movedPath = _ProgressLengthTable.of(moved);
    // 표본 진행 비율: 거의 제자리면 지금 꼬리 점 시각 그대로, 아니면 1/15초 간격
    final List<double> sampleProgresses =
        kept.share >= _minimumKeptShapeForSameSamples
        ? kept.progresses.sublist(1)
        : _toUniformProgresses(durationSeconds);
    return <TrajectoryPoint>[
      for (final double progress in sampleProgresses)
        TrajectoryPoint(
          time:
              startTime +
              Duration(
                microseconds:
                    (durationSeconds *
                            Duration.microsecondsPerSecond *
                            progress)
                        .round(),
              ),
          position: progress >= 1
              ? storedLanding
              : kept.positionAt(moved, movedPath, progress),
        ),
    ];
  }

  /// 꼬리 시간을 1/15초 간격으로 나눈 진행 비율 (0 제외, 끝 1)
  static List<double> _toUniformProgresses(double durationSeconds) {
    final int stepCount = math.max(
      1,
      (durationSeconds / TrajectoryLandingBend.appendedTailPointSpacingSeconds)
          .ceil(),
    );
    return <double>[
      for (int step = 1; step <= stepCount; step++) step / stepCount,
    ];
  }
}

/// 지금 꼬리의 남은 모양: 점별 진행 비율·길이 비율, 같은 길이 비율의 이전 맞춤 곡선과의 차이
class _KeptTailShape {
  const _KeptTailShape({
    required this.progresses,
    required this.ratios,
    required this.offsets,
    required this.durationSeconds,
    required this.share,
  });

  factory _KeptTailShape.of({
    required Duration startTime,
    required List<TrajectoryPoint> tailPoints,
    required List<Offset> positions,
    required TrajectoryProjectileTail previous,
    required double keptShare,
  }) {
    final double durationSeconds =
        (tailPoints.last.time - startTime).inMicroseconds /
        Duration.microsecondsPerSecond;
    final List<double> ratios = TrajectoryPolylineLength.toRatios(positions);
    final _ProgressLengthTable previousPath = _ProgressLengthTable.of(previous);
    return _KeptTailShape(
      progresses: <double>[
        0,
        for (final TrajectoryPoint point in tailPoints)
          (point.time - startTime).inMicroseconds /
              Duration.microsecondsPerSecond /
              durationSeconds,
      ],
      ratios: ratios,
      offsets: <Offset>[
        for (int index = 0; index < positions.length; index++)
          positions[index] -
              TrajectoryPolylineLength.interpolate(
                previousPath.ratios,
                previousPath.positions,
                ratios[index],
              ),
      ],
      durationSeconds: durationSeconds,
      share: keptShare,
    );
  }

  // 점별 진행 비율 (0 이음새 > 1 착지), 길이 비율, 남은 모양
  final List<double> progresses;
  final List<double> ratios;
  final List<Offset> offsets;
  // 지금 꼬리 시간 (초)
  final double durationSeconds;
  // 남기는 비율 (0 새 꼬리만, 1 지금 꼬리 그대로)
  final double share;

  /// 진행 비율 > 새 꼬리 위치 + 남은 모양 (시각 > 길이 비율도 남기는 비율만큼 지금 꼬리 배분을 섞음)
  Offset positionAt(
    TrajectoryProjectileTail moved,
    _ProgressLengthTable movedPath,
    double progress,
  ) {
    final double lengthRatio = lerpDouble(
      movedPath.ratioAt(progress),
      TrajectoryPolylineLength.interpolateNumber(progresses, ratios, progress),
      share,
    )!;
    return moved.positionAt(movedPath.progressAt(lengthRatio)) +
        TrajectoryPolylineLength.interpolate(ratios, offsets, lengthRatio) *
            share;
  }
}

/// 꼬리 곡선의 진행 비율 <-> 길이 비율 표 (표본 64칸)
class _ProgressLengthTable {
  const _ProgressLengthTable(this.progresses, this.positions, this.ratios);

  factory _ProgressLengthTable.of(TrajectoryProjectileTail tail) {
    final List<double> progresses = <double>[
      for (
        int index = 0;
        index <= TrajectoryMovedProjectileTail._pathSampleCount;
        index++
      )
        index / TrajectoryMovedProjectileTail._pathSampleCount,
    ];
    final List<Offset> positions = <Offset>[
      for (final double progress in progresses) tail.positionAt(progress),
    ];
    return _ProgressLengthTable(
      progresses,
      positions,
      TrajectoryPolylineLength.toRatios(positions),
    );
  }

  final List<double> progresses;
  final List<Offset> positions;
  final List<double> ratios;

  double ratioAt(double progress) =>
      TrajectoryPolylineLength.interpolateNumber(progresses, ratios, progress);

  double progressAt(double ratio) =>
      TrajectoryPolylineLength.interpolateNumber(ratios, progresses, ratio);
}
