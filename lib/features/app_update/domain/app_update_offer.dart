/// 스토어에서 지금 받을 수 있는 새 판
class AppUpdateOffer {
  const AppUpdateOffer({
    required this.versionLabel,
    required this.storePage,
    this.isRequired = false,
  });

  /// "나중에" 기록에 쓰는 새 판 표시 (iOS `0.90.0`, Android `build-412`)
  final String versionLabel;

  /// 앱 안에서 못 받을 때 여는 스토어 페이지
  final Uri storePage;

  /// 새 영상 분석을 업데이트 뒤로 미루는 안내
  final bool isRequired;
}
