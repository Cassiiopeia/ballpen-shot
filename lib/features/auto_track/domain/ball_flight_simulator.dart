import 'dart:math' as math;

/// 3차원 벡터 (카메라 좌표: 오른쪽, 위, 앞. 미터)
typedef SpaceVector = ({double right, double up, double forward});

/// 비행 표본: 발사 뒤 경과 시간(초)과 위치
typedef FlightSample = ({double elapsedSeconds, SpaceVector position});

/// 골프공 비행 적분: 중력 + 항력 + 백스핀 양력 > 지면 높이로 돌아올 때까지의 표본
/// 항력·양력 계수는 스핀 비(회전 표면 속도 / 공 속도)에 따라 변하고, 스핀은 시간에 따라 줄어듦
/// 계수는 근사식: 투어 평균 드라이버·7번 아이언·피칭 웨지의 캐리와 정점 높이에 맞춰 확인
abstract final class BallFlightSimulator {
  // 규격 골프공: 질량 45.93g, 지름 42.67mm
  static const double ballMassKilograms = 0.04593;
  static const double ballRadiusMeters = 0.021335;
  // 공기 밀도 (kg/m^3, 해수면 15도)
  static const double airDensity = 1.225;
  static const double gravityMetersPerSecondSquared = 9.81;
  // 항력 계수 = 기본 + 1차 * 스핀 비 + 2차 * 스핀 비^2
  static const double dragBase = 0.21;
  static const double dragSpinLinear = 0.18;
  static const double dragSpinSquare = 0.06;
  // 양력 계수 = 계수 * 스핀 비^지수 (상한 있음)
  static const double liftFactor = 0.43;
  static const double liftExponent = 0.4;
  static const double maximumLiftCoefficient = 0.34;
  // 스핀 감쇠 시간 상수 (초): 초당 약 4% 감소
  static const double spinDecaySeconds = 25;
  static const double maximumFlightSeconds = 12;
  // 적분 간격 (초)
  static const double stepSeconds = 0.002;
  // 분당 회전수 > 초당 라디안
  static const double radiansPerSecondPerRpm = 2 * math.pi / 60;

  static List<FlightSample> simulate({
    required SpaceVector startPosition,
    required SpaceVector startVelocity,
    required double backspinRpm,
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
    final double startSpin = backspinRpm * radiansPerSecondPerRpm;
    final List<FlightSample> samples = <FlightSample>[
      (elapsedSeconds: 0, position: startPosition),
    ];
    while (elapsedSeconds < maximumFlightSeconds) {
      final double speed = math.sqrt(
        velocityRight * velocityRight +
            velocityUp * velocityUp +
            velocityForward * velocityForward,
      );
      final double safeSpeed = math.max(speed, 1e-6);
      final double spin =
          startSpin * math.exp(-elapsedSeconds / spinDecaySeconds);
      final double spinRatio = spin * ballRadiusMeters / safeSpeed;
      final double dragCoefficient =
          dragBase +
          dragSpinLinear * spinRatio +
          dragSpinSquare * spinRatio * spinRatio;
      final double liftCoefficient = math.min(
        liftFactor * math.pow(spinRatio, liftExponent),
        maximumLiftCoefficient,
      );
      // 양력 방향: 진행 방향에 수직인 위쪽 성분
      double liftRight = -velocityRight * velocityUp / (safeSpeed * safeSpeed);
      double liftUp = 1 - velocityUp * velocityUp / (safeSpeed * safeSpeed);
      double liftForward =
          -velocityForward * velocityUp / (safeSpeed * safeSpeed);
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
