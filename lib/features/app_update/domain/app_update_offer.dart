/// 스토어에서 지금 받을 수 있는 새 판
class AppUpdateOffer {
  const AppUpdateOffer({
    required this.versionLabel,
    required this.storePage,
    this.storeVersion,
    this.reasons = const <String>[],
    this.headline,
    this.isRequired = false,
  });

  /// "나중에" 기록에 쓰는 새 판 표시 (iOS `0.90.0`, Android `build-412`)
  final String versionLabel;

  /// 앱 안에서 못 받을 때 여는 스토어 페이지
  final Uri storePage;

  /// 받게 될 버전 이름 (Android 는 Play 가 알려 주지 않아 null)
  final String? storeVersion;

  /// 새 소식에서 가져온 이유 줄
  final List<String> reasons;

  /// 판마다 정한 제목 (null: 일반 제목)
  final String? headline;

  /// 닫을 수 없는 안내
  final bool isRequired;
}
