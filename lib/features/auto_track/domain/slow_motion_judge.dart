/// 속도 검사 결과: 시간 배율(재생 시간 / 실제 시간, 발사로 볼 수 없는 속도면 null)과 슬로모션 여부
typedef SlowMotionJudgement = ({double? timeScale, bool isSuspected});

/// 발사 속도 검사: 발사로 볼 속도 범위 확인 > 시간 배율
/// 배율 2가지: 영상 메타데이터 배율(알 때) / 모를 때 속도 추정 (풀스윙보다 훨씬 느리면 배율 2·4·8 중 그럴듯한 값, 슬로모션 의심)
/// 추정 배율로 의심되면 초안만 버리고 관측 점은 남김 (칩샷처럼 실제로 느린 공도 선은 유지)
abstract final class SlowMotionJudge {
  // 발사로 보는 관측 속도 범위 (m/s). 하한 아래는 파편·흔들림
  static const double minimumLaunchSpeed = 5;
  static const double maximumLaunchSpeed = 120;
  // 실시간 영상의 시간 배율
  static const double realTimeScale = 1;
  // 배율을 모를 때: 실시간 샷으로 보는 최소 속도, 배율 후보와 배율 적용 뒤 기대 속도 범위·중심 (m/s)
  static const double minimumRealTimeSpeed = 20;
  static const List<double> timeScaleCandidates = <double>[2, 4, 8];
  static const double minimumPlausibleSpeed = 40;
  static const double maximumPlausibleSpeed = 80;
  static const double typicalSpeed = 60;

  /// metadataTimeScale: 영상 메타데이터 배율 (모르면 null > 속도로 추정)
  static SlowMotionJudgement judge(
    double launchSpeedMetersPerSecond, {
    double? metadataTimeScale,
  }) {
    if (metadataTimeScale != null) {
      return _judgeWithMetadata(launchSpeedMetersPerSecond, metadataTimeScale);
    }
    if (!isLaunchSpeedInRange(launchSpeedMetersPerSecond)) {
      return (timeScale: null, isSuspected: false);
    }
    if (launchSpeedMetersPerSecond >= minimumRealTimeSpeed) {
      return (timeScale: realTimeScale, isSuspected: false);
    }
    final double? estimated = _estimateTimeScale(launchSpeedMetersPerSecond);
    return (timeScale: estimated, isSuspected: estimated != null);
  }

  /// 관측 속도가 발사로 볼 범위 안인지 (파편·흔들림보다 빠르고 상한 이하)
  static bool isLaunchSpeedInRange(double launchSpeedMetersPerSecond) =>
      launchSpeedMetersPerSecond >= minimumLaunchSpeed &&
      launchSpeedMetersPerSecond <= maximumLaunchSpeed;

  /// 메타데이터 배율 적용 속도로 범위 확인
  static SlowMotionJudgement _judgeWithMetadata(
    double launchSpeedMetersPerSecond,
    double metadataTimeScale,
  ) {
    if (!isLaunchSpeedInRange(launchSpeedMetersPerSecond * metadataTimeScale)) {
      return (timeScale: null, isSuspected: false);
    }
    return (
      timeScale: metadataTimeScale,
      isSuspected: metadataTimeScale > realTimeScale,
    );
  }

  /// 배율 후보 중 적용 속도가 기대 범위 안이고 중심에 가장 가까운 것 (없으면 null)
  static double? _estimateTimeScale(double launchSpeedMetersPerSecond) {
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
    return bestTimeScale;
  }
}
