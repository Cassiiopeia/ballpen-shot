/// 스토어 코드 화면을 연 결과
enum PromoRedeemStart {
  // 앱 밖 화면으로 넘어감: 돌아올 때 확인 (Android)
  opened,
  // 앱 안 시트가 닫힘: 바로 확인 (iOS)
  closed,
  // 코드를 쓸 수 없는 OS 판 (iOS 16.3 미만)
  unsupportedSystem,
  failed,
}

/// 코드 확인은 스토어가 함: 앱은 스토어의 코드 화면을 열기만 함
abstract interface class PromoCodeRedemption {
  /// code: Android 는 Play 화면에 채워 넣음, iOS 시스템 시트는 채울 수 없어 쓰지 않음
  Future<PromoRedeemStart> open({String? code});
}
