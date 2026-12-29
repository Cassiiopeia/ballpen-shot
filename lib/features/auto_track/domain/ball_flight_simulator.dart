import 'dart:math' as math;

/// 3차원 벡터 (카메라 좌표: 오른쪽, 위, 앞. 미터)
typedef SpaceVector = ({double right, double up, double forward});

/// 비행 표본: 발사 뒤 경과 시간(초)과 위치
typedef FlightSample = ({double elapsedSeconds, SpaceVector position});

/// 골프공 비행 적분: 중력 + 항력 + 백스핀 양력 > 지면 높이로 돌아올 때까지의 표본
/// 항력·양력 계수는 스핀 비(회전 표면 속도 / 공 속도)에 따라 변하고, 스핀은 시간에 따라 줄어듦
/// 공이 느려지면(초속 35m 아래) 항력이 커짐: 내려올 때 각이 섬
/// 계수는 근사식: 투어 평균 드라이버·7번 아이언·피칭 웨지의 캐리·정점 높이·착지각에 맞춰 확인 (#625)
abstract final class BallFlightSimulator {
  // 규격 골프공: 질량 45.93g, 지름 42.67mm
  static const double ballMassKilograms = 0.04593;
  static const double ballRadiusMeters = 0.021335;
  // 공기 밀도 (kg/m^3, 해수면 15도)
  static const double airDensity = 1.225;
  static const double gravityMetersPerSecondSquared = 9.81;
  // 항력 계수 = 기본 + 저속 상승 + 1차 * 스핀 비 + 2차 * 스핀 비^2
  static const double dragBase = 0.21;
  static const double dragSpinLinear = 0.18;
  static const double dragSpinSquare = 0.06;
  // 저속 항력 상승: 초속 35m에서 0, 21m 이하에서 최대 (사이는 smoothstep)
  static const double lowSpeedDragRise = 0.12;
  static const double lowSpeedDragStartMetersPerSecond = 35;
  static const double lowSpeedDragFullMetersPerSecond = 21;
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

  /// sideLiftRatio: 옆 휨 힘 / 양력 (진행 방향 수직 수평, + 오른쪽, 0 = 휨 없음)
  /// groundUpMeters: 착지 지면 높이 (없으면 출발 높이, 높은 티에서 내려치는 장면만 지정)
  /// integrationStepSeconds·flightSecondsLimit: 맞춤 반복처럼 거친 간격·짧은 구간만 필요할 때 조정
  static List<FlightSample> simulate({
    required SpaceVector startPosition,
    required SpaceVector startVelocity,
    required double backspinRpm,
    double sideLiftRatio = 0,
    double integrationStepSeconds = stepSeconds,
    double flightSecondsLimit = maximumFlightSeconds,
    double? groundUpMeters,
  }) {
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
    while (elapsedSeconds < flightSecondsLimit) {
      final SpaceVector acceleration = _accelerationOf(
        (right: velocityRight, up: velocityUp, forward: velocityForward),
        spinRadiansPerSecond:
            startSpin * math.exp(-elapsedSeconds / spinDecaySeconds),
        sideLiftRatio: sideLiftRatio,
      );
      final double step = integrationStepSeconds;
      velocityRight += acceleration.right * step;
      velocityUp += acceleration.up * step;
      velocityForward += acceleration.forward * step;
      right += velocityRight * step;
      up += velocityUp * step;
      forward += velocityForward * step;
      elapsedSeconds += step;
      samples.add((
        elapsedSeconds: elapsedSeconds,
        position: (right: right, up: up, forward: forward),
      ));
      if (up < (groundUpMeters ?? startPosition.up) && velocityUp < 0) break;
    }
    return samples;
  }

  /// 속도·회전 > 가속도 (항력 + 백스핀 양력 + 옆 휨 + 중력)
  static SpaceVector _accelerationOf(
    SpaceVector velocity, {
    required double spinRadiansPerSecond,
    required double sideLiftRatio,
  }) {
    const double crossSectionArea =
        math.pi * ballRadiusMeters * ballRadiusMeters;
    const double aerodynamicFactor =
        0.5 * airDensity * crossSectionArea / ballMassKilograms;
    final double speed = math.sqrt(
      velocity.right * velocity.right +
          velocity.up * velocity.up +
          velocity.forward * velocity.forward,
    );
    final double safeSpeed = math.max(speed, 1e-6);
    final double spinRatio =
        spinRadiansPerSecond * ballRadiusMeters / safeSpeed;
    final double dragCoefficient =
        dragBase +
        _lowSpeedDragOf(speed) +
        dragSpinLinear * spinRatio +
        dragSpinSquare * spinRatio * spinRatio;
    final double liftCoefficient = math.min(
      liftFactor * math.pow(spinRatio, liftExponent),
      maximumLiftCoefficient,
    );
    final SpaceVector liftDirection = _liftDirection(velocity, safeSpeed);
    final double drag = aerodynamicFactor * dragCoefficient * speed;
    final double lift = aerodynamicFactor * liftCoefficient * speed * speed;
    // 옆 휨 방향: 수평 진행 방향을 오른쪽으로 90도 돌린 단위 벡터
    final double horizontalSpeed = math.max(
      math.sqrt(
        velocity.right * velocity.right + velocity.forward * velocity.forward,
      ),
      1e-9,
    );
    final double side = lift * sideLiftRatio;
    return (
      right:
          -drag * velocity.right +
          lift * liftDirection.right +
          side * (velocity.forward / horizontalSpeed),
      up:
          -drag * velocity.up +
          lift * liftDirection.up -
          gravityMetersPerSecondSquared,
      forward:
          -drag * velocity.forward +
          lift * liftDirection.forward +
          side * (-velocity.right / horizontalSpeed),
    );
  }

  /// 속도 > 저속 항력 상승분 (35m/s 이상 0, 21m/s 이하 lowSpeedDragRise)
  static double _lowSpeedDragOf(double speed) {
    final double share =
        ((lowSpeedDragStartMetersPerSecond - speed) /
                (lowSpeedDragStartMetersPerSecond -
                    lowSpeedDragFullMetersPerSecond))
            .clamp(0.0, 1.0);
    return lowSpeedDragRise * share * share * (3 - 2 * share);
  }

  /// 양력 방향 단위 벡터: 진행 방향에 수직인 위쪽 성분
  static SpaceVector _liftDirection(SpaceVector velocity, double safeSpeed) {
    final double speedSquared = safeSpeed * safeSpeed;
    final double liftRight = -velocity.right * velocity.up / speedSquared;
    final double liftUp = 1 - velocity.up * velocity.up / speedSquared;
    final double liftForward = -velocity.forward * velocity.up / speedSquared;
    final double liftLength = math.max(
      math.sqrt(
        liftRight * liftRight + liftUp * liftUp + liftForward * liftForward,
      ),
      1e-9,
    );
    return (
      right: liftRight / liftLength,
      up: liftUp / liftLength,
      forward: liftForward / liftLength,
    );
  }
}
