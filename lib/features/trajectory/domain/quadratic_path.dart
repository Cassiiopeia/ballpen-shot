import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';

/// 2차 곡선 경로: 매개변수 u > 위치 = base + slope * u + bend * u^2
/// 2차식이라 곡률 부호가 바뀌지 않음 (S자·꺾임 없음)
@immutable
class QuadraticPath implements TrajectoryPath {
  const QuadraticPath({
    required this.base,
    required this.slope,
    required this.bend,
  });

  // 속도·곡률 검사 구간의 칸 수
  static const int _checkCount = 64;

  final Offset base;
  final Offset slope;
  final Offset bend;

  @override
  Offset positionAt(double parameter) =>
      base + slope * parameter + bend * (parameter * parameter);

  Offset velocityAt(double parameter) => slope + bend * (2 * parameter);

  /// 곡률 (1/정규화 거리). 속도가 0에 가까우면 무한대
  double curvatureAt(double parameter) {
    final Offset velocity = velocityAt(parameter);
    final double speed = velocity.distance;
    if (speed < 1e-12) return double.infinity;
    final Offset acceleration = bend * 2;
    final double crossProduct =
        velocity.dx * acceleration.dy - velocity.dy * acceleration.dx;
    return crossProduct.abs() / (speed * speed * speed);
  }

  /// 휨 계수를 factor배 (0이면 직선)
  QuadraticPath withBendScaled(double factor) =>
      QuadraticPath(base: base, slope: slope, bend: bend * factor);

  /// 공다운 모양인지: 좌우 방향 반전 없음, 위로 오른 뒤 정점 한 번 지나 내려옴 (내려가다 다시 오르기 금지)
  /// 화면 y는 아래가 +라 y 속도 음수 = 상승
  bool hasPhysicalShape(double startParameter, double endParameter) {
    const double tolerance = 1e-6;
    final Offset startVelocity = velocityAt(startParameter);
    final Offset endVelocity = velocityAt(endParameter);
    final bool isHorizontalReversed =
        startVelocity.dx * endVelocity.dx < -tolerance * tolerance;
    final bool isDescendingThenRising =
        startVelocity.dy > tolerance && endVelocity.dy < -tolerance;
    return !isHorizontalReversed && !isDescendingThenRising;
  }

  /// 구간 안 최소 속력 / 평균 속력 (0에 가까우면 되돌아오는 접힘)
  double minimumSpeedRatio(double startParameter, double endParameter) {
    double minimumSpeed = double.infinity;
    double speedSum = 0;
    for (int index = 0; index <= _checkCount; index++) {
      final double speed = velocityAt(
        startParameter + (endParameter - startParameter) * index / _checkCount,
      ).distance;
      minimumSpeed = math.min(minimumSpeed, speed);
      speedSum += speed;
    }
    final double meanSpeed = speedSum / (_checkCount + 1);
    return meanSpeed < 1e-12 ? 0 : minimumSpeed / meanSpeed;
  }

  /// 구간 안 최대 곡률
  double maximumCurvature(double startParameter, double endParameter) {
    double maximum = 0;
    for (int index = 0; index <= _checkCount; index++) {
      maximum = math.max(
        maximum,
        curvatureAt(
          startParameter +
              (endParameter - startParameter) * index / _checkCount,
        ),
      );
    }
    return maximum;
  }
}
