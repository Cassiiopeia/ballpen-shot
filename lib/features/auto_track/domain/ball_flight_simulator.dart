import 'dart:math' as math;

/// 3차원 벡터 (카메라 좌표: 오른쪽, 위, 앞. 미터)
typedef SpaceVector = ({double right, double up, double forward});

/// 비행 표본: 발사 뒤 경과 시간(초)과 위치
typedef FlightSample = ({double elapsedSeconds, SpaceVector position});

/// 골프공 비행 적분: 중력 + 항력 + 백스핀 양력 > 지면 높이로 돌아올 때까지의 표본
abstract final class BallFlightSimulator {
  static const double ballRadiusMeters = 0.02135;
  static const double ballMassKilograms = 0.0459;
  // 공기 밀도 (kg/m^3)
  static const double airDensity = 1.2;
  static const double dragCoefficient = 0.25;
  static const double gravityMetersPerSecondSquared = 9.81;
  static const double maximumFlightSeconds = 12;
  // 적분 간격 (초)
  static const double stepSeconds = 0.002;

  static List<FlightSample> simulate({
    required SpaceVector startPosition,
    required SpaceVector startVelocity,
    required double liftCoefficient,
  }) {
    const double crossSectionArea =
        math.pi * ballRadiusMeters * ballRadiusMeters;
    const double aerodynamicFactor =
        0.5 * airDensity * crossSectionArea / ballMassKilograms;
    double right = startPosition.right;
    double up = startPosition.up;
    double forward = startPosition.forward;
    double velocityRight = startVelocity.right;
    double velocityUp = startVelocity.up;
    double velocityForward = startVelocity.forward;
    double elapsedSeconds = 0;
    final List<FlightSample> samples = <FlightSample>[
      (elapsedSeconds: 0, position: startPosition),
    ];
    while (elapsedSeconds < maximumFlightSeconds) {
      final double speed = math.sqrt(
        velocityRight * velocityRight +
            velocityUp * velocityUp +
            velocityForward * velocityForward,
      );
      final double safeSpeedSquared = math.max(speed * speed, 1e-9);
      // 양력 방향: 진행 방향에 수직인 위쪽 성분
      double liftRight = -velocityRight * velocityUp / safeSpeedSquared;
      double liftUp = 1 - velocityUp * velocityUp / safeSpeedSquared;
      double liftForward = -velocityForward * velocityUp / safeSpeedSquared;
      final double liftLength = math.max(
        math.sqrt(
          liftRight * liftRight + liftUp * liftUp + liftForward * liftForward,
        ),
        1e-9,
      );
      liftRight /= liftLength;
      liftUp /= liftLength;
      liftForward /= liftLength;
      final double drag = aerodynamicFactor * dragCoefficient * speed;
      final double lift = aerodynamicFactor * liftCoefficient * speed * speed;
      velocityRight += (-drag * velocityRight + lift * liftRight) * stepSeconds;
      velocityUp +=
          (-drag * velocityUp + lift * liftUp - gravityMetersPerSecondSquared) *
          stepSeconds;
      velocityForward +=
          (-drag * velocityForward + lift * liftForward) * stepSeconds;
      right += velocityRight * stepSeconds;
      up += velocityUp * stepSeconds;
      forward += velocityForward * stepSeconds;
      elapsedSeconds += stepSeconds;
      samples.add((
        elapsedSeconds: elapsedSeconds,
        position: (right: right, up: up, forward: forward),
      ));
      if (up < startPosition.up && velocityUp < 0) break;
    }
    return samples;
  }
}
