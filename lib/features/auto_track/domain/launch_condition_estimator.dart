import 'dart:math' as math;

import 'ball_flight_simulator.dart';

/// 클럽 구간: driver 드라이버·우드, iron 아이언, wedge 웨지
enum ClubCategory { driver, iron, wedge }

/// 물리 계산에 넣을 발사 조건: 속도 벡터, 백스핀, 추정한 클럽 구간
class LaunchCondition {
  const LaunchCondition({
    required this.velocity,
    required this.backspinRpm,
    required this.clubCategory,
    required this.speedMetersPerSecond,
    required this.elevationDegrees,
  });

  final SpaceVector velocity;
  final double backspinRpm;
  final ClubCategory clubCategory;
  final double speedMetersPerSecond;
  final double elevationDegrees;
}

/// 발사 조건 추정: 관측한 발사 속도 > 발사각·속도를 현실 범위로 정리 > 클럽 구간 > 백스핀
/// 관측 점이 적으면 발사각을 일반적인 값 쪽으로 당김 (점 몇 개로는 깊이 방향 속도가 불확실)
/// 일반적인 값보다 낮게 관측되면 아주 약하게만 당김 (낮은 라이너는 관측이 지배)
abstract final class LaunchConditionEstimator {
  // 물리 계산에 쓰는 발사 속도 범위 (m/s)
  static const double minimumSpeed = 12;
  static const double maximumSpeed = 85;
  // 발사각 범위와 일반적인 값 (도)
  static const double minimumElevationDegrees = 6;
  static const double maximumElevationDegrees = 40;
  static const double typicalElevationDegrees = 14;
  // 관측만 믿는 궤적 점 수 (그 미만이면 일반적인 값과 섞음)
  // 섞는 비중 상한: 일반적인 값 이상은 절반, 낮게 관측되면 1할
  static const int trustedPointCount = 6;
  static const double maximumPriorWeight = 0.5;
  static const double maximumLowLaunchPriorWeight = 0.1;
  // 클럽 구간 경계: 드라이버(빠르고 낮음), 웨지(높거나 느림)
  static const double driverMinimumSpeed = 60;
  static const double driverMaximumElevationDegrees = 15;
  static const double wedgeMinimumElevationDegrees = 22;
  static const double wedgeMaximumSpeed = 46;
  // 클럽 구간별 백스핀 (rpm): 드라이버, 웨지, 아이언은 발사각 12~20도에서 4500~7500
  static const double driverBackspinRpm = 2700;
  static const double wedgeBackspinRpm = 9300;
  static const double ironLowElevationDegrees = 12;
  static const double ironHighElevationDegrees = 20;
  static const double ironLowBackspinRpm = 4500;
  static const double ironHighBackspinRpm = 7500;

  /// timeScale: 재생 시간 / 실제 시간 (슬로모션 배율, 보통 1)
  static LaunchCondition estimate({
    required SpaceVector observedVelocity,
    required int trackPointCount,
    double timeScale = 1,
  }) {
    final double horizontalSpeed =
        math.sqrt(
          observedVelocity.right * observedVelocity.right +
              observedVelocity.forward * observedVelocity.forward,
        ) *
        timeScale;
    final double verticalSpeed = observedVelocity.up * timeScale;
    final double observedSpeed = math.sqrt(
      horizontalSpeed * horizontalSpeed + verticalSpeed * verticalSpeed,
    );
    final double observedElevation =
        math.atan2(verticalSpeed, math.max(horizontalSpeed, 1e-9)) *
        180 /
        math.pi;
    final double priorWeight =
        (observedElevation < typicalElevationDegrees
            ? maximumLowLaunchPriorWeight
            : maximumPriorWeight) *
        ((trustedPointCount - trackPointCount) / trustedPointCount).clamp(
          0.0,
          1.0,
        );
    final double elevationDegrees =
        (observedElevation * (1 - priorWeight) +
                typicalElevationDegrees * priorWeight)
            .clamp(minimumElevationDegrees, maximumElevationDegrees);
    final double speed = observedSpeed.clamp(minimumSpeed, maximumSpeed);
    final ClubCategory clubCategory = _toClubCategory(speed, elevationDegrees);
    // 좌우 방향은 관측 그대로, 속도와 발사각만 정리한 값으로
    final double elevation = elevationDegrees * math.pi / 180;
    final double headingScale =
        speed * math.cos(elevation) / math.max(horizontalSpeed, 1e-9);
    return LaunchCondition(
      velocity: (
        right: observedVelocity.right * timeScale * headingScale,
        up: speed * math.sin(elevation),
        forward: observedVelocity.forward * timeScale * headingScale,
      ),
      backspinRpm: _toBackspinRpm(clubCategory, elevationDegrees),
      clubCategory: clubCategory,
      speedMetersPerSecond: speed,
      elevationDegrees: elevationDegrees,
    );
  }

  static ClubCategory _toClubCategory(double speed, double elevationDegrees) {
    if (speed >= driverMinimumSpeed &&
        elevationDegrees < driverMaximumElevationDegrees) {
      return ClubCategory.driver;
    }
    if (elevationDegrees >= wedgeMinimumElevationDegrees ||
        speed < wedgeMaximumSpeed) {
      return ClubCategory.wedge;
    }
    return ClubCategory.iron;
  }

  static double _toBackspinRpm(
    ClubCategory clubCategory,
    double elevationDegrees,
  ) {
    switch (clubCategory) {
      case ClubCategory.driver:
        return driverBackspinRpm;
      case ClubCategory.wedge:
        return wedgeBackspinRpm;
      case ClubCategory.iron:
        final double share =
            ((elevationDegrees - ironLowElevationDegrees) /
                    (ironHighElevationDegrees - ironLowElevationDegrees))
                .clamp(0.0, 1.0);
        return ironLowBackspinRpm +
            (ironHighBackspinRpm - ironLowBackspinRpm) * share;
    }
  }
}
