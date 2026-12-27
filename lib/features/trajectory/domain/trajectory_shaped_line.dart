import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 사용자가 손댄 선: 지금 그려진 선 + 부드러운 변위 > 저장한 선 (점은 선 위의 손잡이)
/// 점에서 다시 맞추지 않아 끈 곳 말고는 모양이 그대로 (#1039)
extension BallFlightShapedLine on BallFlight {
  // 저장한 선의 시간 간격 (60fps 한 장면: 다시 그린 선이 0.3px 안)
  static const Duration _sampleStep = Duration(milliseconds: 16);
  // 격자 시각이 점 시각에 이보다 가까우면 점 시각만 씀
  static const Duration _minimumSampleGap = Duration(milliseconds: 4);
  // 선 길이를 재는 화면 비율 (영상 비율을 모를 때, 세로 영상 가로/세로)
  static const double _fallbackAspectRatio = 9 / 16;

  /// 지금 그려진 선을 저장한 타구 (점만 늘리는 편집에서 선이 바뀌지 않게)
  BallFlight keepingLineOf(BallFlight shown) => _displaced(
    shown._sampleShownLine(points),
    Offset.zero,
    weightAt: (_) => 0,
  );

  /// time의 선 자리를 delta만큼 옮긴 타구: 선 길이를 따라 출발·착지에서 0, time에서 1인 봉우리
  BallFlight bentAt(Duration time, Offset delta, {double? videoAspectRatio}) {
    final List<TrajectoryPoint> line = _sampleShownLine(<TrajectoryPoint>[
      ...points,
      TrajectoryPoint(time: time, position: Offset.zero),
    ]);
    final List<double> lengths = _toLengths(line, videoAspectRatio);
    final double anchor = lengths[_findNearestIndex(line, time)];
    return _displaced(
      line,
      delta,
      weightAt: (int index) => lengths[index] <= anchor
          ? _ease(1 - (anchor - lengths[index]) / math.max(1e-9, anchor))
          : _ease(
              1 -
                  (lengths[index] - anchor) /
                      math.max(1e-9, lengths.last - anchor),
            ),
    );
  }

  /// 착지를 storedLanding으로 옮긴 타구: 정점부터 착지까지만 따라감 (정점·올라가는 선 그대로)
  BallFlight bentToLanding(Offset storedLanding, {double? videoAspectRatio}) {
    final List<TrajectoryPoint> line = _sampleShownLine(points);
    final List<double> lengths = _toLengths(line, videoAspectRatio);
    int apex = 0;
    for (int index = 1; index < line.length; index++) {
      if (line[index].position.dy < line[apex].position.dy) apex = index;
    }
    // 올라가는 중에 끝난 선은 선 전체가 따라감
    final double start = apex == line.length - 1 ? 0 : lengths[apex];
    final BallFlight bent = _displaced(
      line,
      storedLanding - line.last.position,
      weightAt: (int index) => _ease(
        (lengths[index] - start) / math.max(1e-9, lengths.last - start),
      ),
    );
    return bent.withShapedLine(
      points: bent.points,
      line: bent.shapedLine,
      tail: extrapolatedTail?.withLandingMoved(),
    );
  }

  // 선과 점을 같은 변위로 옮김 (점은 새 선 위)
  BallFlight _displaced(
    List<TrajectoryPoint> line,
    Offset delta, {
    required double Function(int index) weightAt,
  }) {
    final List<TrajectoryPoint> moved = <TrajectoryPoint>[
      for (int index = 0; index < line.length; index++)
        TrajectoryPoint(
          time: line[index].time,
          position: line[index].position + delta * weightAt(index),
        ),
    ];
    return withShapedLine(
      points: <TrajectoryPoint>[
        for (final TrajectoryPoint point in points)
          TrajectoryPoint(
            time: point.time,
            position: moved[_findNearestIndex(moved, point.time)].position,
          ),
      ],
      line: moved,
    );
  }

  // 지금 그려진 선의 시간 표본 (점 시각 포함)
  List<TrajectoryPoint> _sampleShownLine(List<TrajectoryPoint> anchors) {
    final Duration start = curve.startTime;
    final Duration end = curve.endTime;
    final List<Duration> required = <Duration>[
      start,
      end,
      for (final TrajectoryPoint point in anchors)
        if (point.time > start && point.time < end) point.time,
    ];
    final List<Duration> times = <Duration>[
      ...required,
      for (Duration time = start; time < end; time += _sampleStep)
        if (required.every(
          (Duration kept) => (kept - time).abs() > _minimumSampleGap,
        ))
          time,
    ]..sort();
    return <TrajectoryPoint>[
      for (final Duration time in times.toSet())
        TrajectoryPoint(time: time, position: curve.positionAt(time)!),
    ];
  }

  // 화면에 보이는 길이 (가로는 영상 비율만큼 줄임)
  static List<double> _toLengths(
    List<TrajectoryPoint> line,
    double? videoAspectRatio,
  ) {
    final double aspectRatio = videoAspectRatio ?? _fallbackAspectRatio;
    final List<double> lengths = <double>[0];
    for (int index = 1; index < line.length; index++) {
      final Offset step = line[index].position - line[index - 1].position;
      lengths.add(
        lengths.last + Offset(step.dx * aspectRatio, step.dy).distance,
      );
    }
    return lengths;
  }

  static int _findNearestIndex(List<TrajectoryPoint> line, Duration time) {
    int nearest = 0;
    for (int index = 1; index < line.length; index++) {
      if ((line[index].time - time).abs() < (line[nearest].time - time).abs()) {
        nearest = index;
      }
    }
    return nearest;
  }

  // 0..1, 양끝 기울기 0
  static double _ease(double ratio) {
    final double clamped = ratio.clamp(0.0, 1.0);
    return clamped * clamped * (3 - 2 * clamped);
  }
}
