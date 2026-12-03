import 'dart:math' as math;

import 'launch_track_linker.dart';

/// 다음 위치 예측: 직전 걸음을 프레임마다 감쇠비만큼 줄이고 회전율만큼 돌리며 이어 감 (원근 감속 + 중력 휨)
abstract final class FlightMotionPredictor {
  // 예측에 반영하는 최근 걸음 수
  static const int recentStepCount = 3;
  // 걸음 감쇠비 범위 (프레임당): 가속은 없고, 원근으로 줄어드는 공은 0.7배 이상 유지
  static const double minimumStepDecay = 0.7;
  static const double maximumStepDecay = 1;
  // 프레임당 방향 회전 한계 (라디안)
  static const double maximumTurnRadians = 0.3;
  // 진행 방향 일관성: 직전 걸음 방향과의 코사인 하한, 걸음 길이 비율 범위(직전 걸음 대비)와 여유(공 지름 배수)
  static const double minimumHeadingCosine = 0.7;
  static const double minimumStepRatio = 0.25;
  static const double maximumStepRatio = 1.35;
  static const double stepAllowanceDiameters = 1;
  // 정점 머무름: 직전 걸음이 공 지름의 이 배수보다 짧으면 화면에서 거의 멈춘 것
  static const double apexStallStepDiameters = 0.5;

  /// 걸음이 직전 진행 방향과 비슷하고 길이도 직전과 크게 다르지 않은지 (제자리·되돌아가는 물체 제외)
  /// 정점에 머문 공은 아래로 꺾이는 걸음 허용
  static bool isMovingAlongHeading({
    required ({double x, double y}) step,
    required ({double x, double y}) lastVelocity,
    required double diameter,
  }) {
    final double stepLength = _length(step);
    final double lastLength = _length(lastVelocity);
    if (stepLength < 1e-9 || lastLength < 1e-9) return false;
    // 정점에서는 좌우 방향만 유지하고 아래로 꺾이는 것을 허용
    if (isStalledAtApex(lastVelocity, diameter)) {
      return step.x * lastVelocity.x >= 0 &&
          step.y > lastVelocity.y &&
          stepLength <= stepAllowanceDiameters * diameter + lastLength;
    }
    final double cosine =
        (step.x * lastVelocity.x + step.y * lastVelocity.y) /
        (stepLength * lastLength);
    return cosine >= minimumHeadingCosine &&
        stepLength >= minimumStepRatio * lastLength &&
        stepLength <=
            maximumStepRatio * lastLength + stepAllowanceDiameters * diameter;
  }

  /// 올라가던(또는 수평) 공이 화면에서 거의 멈춤 (화면 y는 아래가 +)
  static bool isStalledAtApex(
    ({double x, double y}) lastVelocity,
    double diameter,
  ) =>
      lastVelocity.y <= 0 &&
      _length(lastVelocity) < apexStallStepDiameters * diameter;

  /// 다음 위치 예측: 최근 걸음의 감쇠비·회전율로 마지막 점에서 프레임 수만큼 이어 감
  static FlightPrediction predict(
    List<LaunchTrackPoint> points,
    int frameIndex,
  ) {
    final List<({double x, double y})> velocities = listRecentVelocities(
      points,
    );
    ({double x, double y}) velocity = velocities.last;
    double decay = maximumStepDecay;
    double turn = 0;
    if (velocities.length >= 2) {
      double decaySum = 0;
      double turnSum = 0;
      for (int index = 1; index < velocities.length; index++) {
        final double previousSpeed = _length(velocities[index - 1]);
        decaySum += previousSpeed < 1e-9
            ? maximumStepDecay
            : _length(velocities[index]) / previousSpeed;
        turnSum += _signedAngle(velocities[index - 1], velocities[index]);
      }
      final int pairCount = velocities.length - 1;
      decay = (decaySum / pairCount).clamp(minimumStepDecay, maximumStepDecay);
      turn = (turnSum / pairCount).clamp(
        -maximumTurnRadians,
        maximumTurnRadians,
      );
    }
    double x = points.last.centerX;
    double y = points.last.centerY;
    final double stepPixels = _length(velocity);
    for (int step = 0; step < frameIndex - points.last.frameIndex; step++) {
      final double cosine = math.cos(turn);
      final double sine = math.sin(turn);
      velocity = (
        x: (velocity.x * cosine - velocity.y * sine) * decay,
        y: (velocity.x * sine + velocity.y * cosine) * decay,
      );
      x += velocity.x;
      y += velocity.y;
    }
    return FlightPrediction(x: x, y: y, stepPixels: stepPixels);
  }

  /// 최근 걸음의 프레임당 이동 벡터 (오래된 것부터, 최소 1개)
  static List<({double x, double y})> listRecentVelocities(
    List<LaunchTrackPoint> points,
  ) {
    final int firstPointIndex = math.max(
      0,
      points.length - 1 - recentStepCount,
    );
    return <({double x, double y})>[
      for (
        int pointIndex = firstPointIndex + 1;
        pointIndex < points.length;
        pointIndex++
      )
        (
          x:
              (points[pointIndex].centerX - points[pointIndex - 1].centerX) /
              (points[pointIndex].frameIndex -
                  points[pointIndex - 1].frameIndex),
          y:
              (points[pointIndex].centerY - points[pointIndex - 1].centerY) /
              (points[pointIndex].frameIndex -
                  points[pointIndex - 1].frameIndex),
        ),
    ];
  }

  static double _length(({double x, double y}) vector) =>
      math.sqrt(vector.x * vector.x + vector.y * vector.y);

  /// 두 벡터 사이 부호 있는 각 (라디안, 화면 좌표 기준 시계 방향이 양수)
  static double _signedAngle(
    ({double x, double y}) from,
    ({double x, double y}) to,
  ) => math.atan2(from.x * to.y - from.y * to.x, from.x * to.x + from.y * to.y);
}

/// 예측 위치(프레임 픽셀)와 직전 걸음 길이(픽셀/프레임)
class FlightPrediction {
  const FlightPrediction({
    required this.x,
    required this.y,
    required this.stepPixels,
  });

  final double x;
  final double y;
  final double stepPixels;
}
