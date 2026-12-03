/// 속도 검사 결과: 시간 배율(재생 시간 / 실제 시간, 발사로 볼 수 없는 속도면 null)과 슬로모션 여부
typedef SlowMotionJudgement = ({double? timeScale, bool isSuspected});

/// 발사 속도 검사: 발사로 볼 속도 범위 확인, 슬로모션은 영상 메타데이터의 배율로만 판정
/// 느린 속도는 슬로모션 근거가 아님 (칩샷·피치샷은 실제로 느림)
abstract final class SlowMotionJudge {
  // 발사로 보는 추정 속도 범위 (m/s). 하한 아래는 파편·흔들림
  static const double minimumLaunchSpeed = 5;
  static const double maximumLaunchSpeed = 120;
  // 실시간 영상의 시간 배율
  static const double realTimeScale = 1;

  static SlowMotionJudgement judge(
    double launchSpeedMetersPerSecond, {
    double metadataTimeScale = realTimeScale,
  }) {
    final double scaledSpeed = launchSpeedMetersPerSecond * metadataTimeScale;
    if (scaledSpeed < minimumLaunchSpeed || scaledSpeed > maximumLaunchSpeed) {
      return (timeScale: null, isSuspected: false);
    }
    return (
      timeScale: metadataTimeScale,
      isSuspected: metadataTimeScale > realTimeScale,
    );
  }
}
