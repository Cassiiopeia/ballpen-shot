import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/weighted_polynomial_fit.dart';

/// 끌어 옮긴 착지까지의 예측 구간: 관측 끝의 위치·속도·휨을 이어받는 시간 기준 곡선 (#602)
/// 세로: 중력 포물선(정점 1개, 휨 일정), 가로: 3차식(착지에서 정확히 만남, 시작 속도·가속도 이어받음)
/// 시작에서 접선·곡률이 연속이라 정점 근처가 꺾이지 않고, 착지를 조금 끌면 조금 변함
class TrajectoryProjectileTail {
  const TrajectoryProjectileTail._({
    required this.start,
    required this.landing,
    required this.durationSeconds,
    required double horizontalSpeed,
    required double horizontalAcceleration,
    required double horizontalJerk,
    required double verticalSpeed,
    required double gravity,
  }) : _horizontalSpeed = horizontalSpeed,
       _horizontalAcceleration = horizontalAcceleration,
       _horizontalJerk = horizontalJerk,
       _verticalSpeed = verticalSpeed,
       _gravity = gravity;

  // 속도·휨을 재는 마지막 관측 점 수 (최소 3)
  static const int _fitPointCount = 8;
  static const int _minimumFitPointCount = 3;
  // 중력(화면 비율/초^2) 하한: 이보다 작으면 모양을 못 믿음
  static const double _minimumGravity = 0.05;
  // 가로 가속도 상한 (중력 대비): 잡음이 곡선을 흔들지 않게
  static const double _maximumHorizontalAccelerationPerGravity = 0.5;

  final Offset start;
  final Offset landing;
  // 시작에서 착지까지 걸리는 시간 (초)
  final double durationSeconds;
  final double _horizontalSpeed;
  final double _horizontalAcceleration;
  final double _horizontalJerk;
  final double _verticalSpeed;
  final double _gravity;

  /// 관측 끝(start)에서 landing까지의 곡선, 맞출 수 없으면 null (착지가 정점보다 높음·점 부족·중력 못 믿음)
  /// observed: 시간순 관측 점 (끝 = start 시각), shape: 정점까지 보여 주는 예측 꼬리 점 (중력 추정 보조, 비어도 됨)
  static TrajectoryProjectileTail? fit({
    required List<TrajectoryPoint> observed,
    required List<TrajectoryPoint> shape,
    required Offset start,
    required Offset landing,
  }) {
    if (observed.length < _minimumFitPointCount) return null;
    final List<TrajectoryPoint> recent = observed.sublist(
      math.max(0, observed.length - _fitPointCount),
    );
    final Duration startTime = recent.last.time;
    final List<double> seconds = <double>[
      for (final TrajectoryPoint point in recent)
        (point.time - startTime).inMicroseconds /
            Duration.microsecondsPerSecond,
    ];
    final List<double> weights = List<double>.filled(recent.length, 1);
    final List<double>? horizontal = WeightedPolynomialFit.fitQuadratic(
      <double>[for (final TrajectoryPoint point in recent) point.position.dx],
      seconds,
      weights,
    );
    final List<double>? vertical = _fitVertical(recent, shape, startTime);
    if (horizontal == null || vertical == null) return null;
    final double gravity = 2 * vertical[2];
    if (gravity < _minimumGravity) return null;
    final double verticalSpeed = vertical[1];
    // 정점 높이 (시작 기준 위로): 착지가 이보다 위면 닿을 수 없음
    final double apexDrop =
        start.dy - verticalSpeed * verticalSpeed / (2 * gravity);
    if (landing.dy <= apexDrop) return null;
    final double fallSeconds = math.sqrt(
      math.max(0, 2 * (landing.dy - apexDrop) / gravity),
    );
    final double duration = -verticalSpeed / gravity + fallSeconds;
    if (duration <= 0) return null;
    final double horizontalAcceleration = (2 * horizontal[2]).clamp(
      -gravity * _maximumHorizontalAccelerationPerGravity,
      gravity * _maximumHorizontalAccelerationPerGravity,
    );
    final double horizontalSpeed = horizontal[1];
    final double jerk =
        (landing.dx -
            start.dx -
            horizontalSpeed * duration -
            horizontalAcceleration * duration * duration / 2) /
        (duration * duration * duration);
    return TrajectoryProjectileTail._(
      start: start,
      landing: landing,
      durationSeconds: duration,
      horizontalSpeed: horizontalSpeed,
      horizontalAcceleration: horizontalAcceleration,
      horizontalJerk: jerk,
      verticalSpeed: verticalSpeed,
      gravity: gravity,
    );
  }

  /// 세로 2차식 [위치, 속도, 휨/2]: 관측 끝 점들 + 예측 꼬리의 정점까지 점 (정점 쪽 점이 중력을 안정시킴)
  static List<double>? _fitVertical(
    List<TrajectoryPoint> recent,
    List<TrajectoryPoint> shape,
    Duration startTime,
  ) {
    final List<TrajectoryPoint> samples = <TrajectoryPoint>[...recent];
    double previousY = recent.last.position.dy;
    for (final TrajectoryPoint point in shape) {
      samples.add(point);
      // 정점을 지난 첫 점까지
      if (point.position.dy > previousY) break;
      previousY = point.position.dy;
    }
    return WeightedPolynomialFit.fitQuadratic(
      <double>[for (final TrajectoryPoint point in samples) point.position.dy],
      <double>[
        for (final TrajectoryPoint point in samples)
          (point.time - startTime).inMicroseconds /
              Duration.microsecondsPerSecond,
      ],
      List<double>.filled(samples.length, 1),
    );
  }

  /// 진행 비율(0 시작, 1 착지) > 위치
  Offset positionAt(double progress) {
    final double seconds = durationSeconds * progress.clamp(0.0, 1.0);
    if (progress >= 1) return landing;
    return Offset(
      start.dx +
          _horizontalSpeed * seconds +
          _horizontalAcceleration * seconds * seconds / 2 +
          _horizontalJerk * seconds * seconds * seconds,
      start.dy + _verticalSpeed * seconds + _gravity * seconds * seconds / 2,
    );
  }
}
