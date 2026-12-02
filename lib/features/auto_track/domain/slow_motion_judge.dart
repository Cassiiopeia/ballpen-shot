/// 슬로모션 판별 결과: 시간 배율(재생 시간 / 실제 시간, 설명할 수 없으면 null)과 의심 여부
typedef SlowMotionJudgement = ({double? timeScale, bool isSuspected});

/// 슬로모션 의심 판별: 추정 발사 속도가 풀스윙보다 훨씬 낮으면 배율 2·4·8 중 그럴듯한 값 추정
/// 속도만으로 정함 (늘어진 타구음 점수는 4배 슬로모션에서 0.1~0.7로 흩어져 근거로 쓰지 않음)
abstract final class SlowMotionJudge {
  // 실시간 영상의 샷으로 보는 추정 발사 속도 범위 (m/s)
  static const double minimumRealTimeSpeed = 20;
  static const double maximumRealTimeSpeed = 120;
  // 배율 후보와 배율 적용 뒤 기대 속도 범위·중심 (m/s)
  static const List<double> timeScaleCandidates = <double>[2, 4, 8];
  static const double minimumPlausibleSpeed = 40;
  static const double maximumPlausibleSpeed = 80;
  static const double typicalSpeed = 60;

  static SlowMotionJudgement judge(double launchSpeedMetersPerSecond) {
    if (launchSpeedMetersPerSecond > maximumRealTimeSpeed) {
      return (timeScale: null, isSuspected: false);
    }
    if (launchSpeedMetersPerSecond >= minimumRealTimeSpeed) {
      return (timeScale: 1, isSuspected: false);
    }
    double? bestTimeScale;
    for (final double timeScale in timeScaleCandidates) {
      final double scaledSpeed = launchSpeedMetersPerSecond * timeScale;
      final bool isPlausible =
          scaledSpeed >= minimumPlausibleSpeed &&
          scaledSpeed <= maximumPlausibleSpeed;
      final bool isCloser =
          bestTimeScale == null ||
          (scaledSpeed - typicalSpeed).abs() <
              (launchSpeedMetersPerSecond * bestTimeScale - typicalSpeed).abs();
      if (isPlausible && isCloser) bestTimeScale = timeScale;
    }
    return (timeScale: bestTimeScale, isSuspected: bestTimeScale != null);
  }
}
