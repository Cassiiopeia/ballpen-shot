import 'package:ballpen_shot/core/config/ad_unit_ids.dart';

/// 광고 1회 표시 결과
class AdShowResult {
  const AdShowResult({this.isShown = false, this.isRewarded = false});

  final bool isShown;
  final bool isRewarded;
}

/// 광고 SDK 통로. 실패는 예외 없이 결과로 (저장은 광고와 무관하게 끝남)
abstract interface class AdGateway {
  /// 이 플랫폼에서 광고를 쓸 수 있는지
  bool get isSupported;

  /// 동의·추적 허용·초기화 (한 번만) 뒤 광고 받아 두기
  Future<void> preload(AdPlacement placement);

  bool isReady(AdPlacement placement);

  /// 받아 둔 광고를 띄우고 닫힐 때까지 기다림
  Future<AdShowResult> show(AdPlacement placement);

  /// 동의를 다시 고르는 입구가 필요한 지역인지 (EEA·영국, 필수 표시)
  Future<bool> isPrivacyOptionsRequired();

  /// 동의 다시 고르기 화면
  Future<void> showPrivacyOptions();
}

/// 광고 없는 플랫폼(웹·데스크톱·시험)
class NoAdGateway implements AdGateway {
  const NoAdGateway();

  @override
  bool get isSupported => false;

  @override
  Future<void> preload(AdPlacement placement) async {}

  @override
  bool isReady(AdPlacement placement) => false;

  @override
  Future<AdShowResult> show(AdPlacement placement) async =>
      const AdShowResult();

  @override
  Future<bool> isPrivacyOptionsRequired() async => false;

  @override
  Future<void> showPrivacyOptions() async {}
}
