/// 평생 이용권 결제 결과
sealed class ProPurchaseEvent {
  const ProPurchaseEvent();
}

/// 구매 완료 또는 복원으로 보유 확인
final class ProOwned extends ProPurchaseEvent {
  const ProOwned();
}

/// 결제 대기 (편의점 결제, 자녀 구매 승인 요청 등): PRO로 열지 않음
final class ProPurchasePending extends ProPurchaseEvent {
  const ProPurchasePending();
}

/// 사용자가 결제를 취소
final class ProPurchaseCancelled extends ProPurchaseEvent {
  const ProPurchaseCancelled();
}

final class ProPurchaseFailed extends ProPurchaseEvent {
  const ProPurchaseFailed(this.reason);

  /// 로그용 사유 (스토어 오류 코드)
  final String reason;
}

/// 평생 이용권 결제 창구: 가격 조회, 구매, 보유 확인
abstract interface class ProPurchaseService {
  /// 구매·복원 결과. 앱 시작 직후부터 구독해야 지난 실행의 결제도 받음
  Stream<ProPurchaseEvent> get events;

  /// 현지화 가격 문자열. null = 상품을 읽지 못함 (오프라인, 상품 미등록)
  Future<String?> loadPrice();

  /// 마지막 상품 조회가 성공했는데 스토어에 상품이 없었는가 (조회 실패는 false)
  bool get isProductMissing;

  /// 결제 창을 띄웠으면 true. 결과는 [events] 로 옴
  Future<bool> buy();

  /// 계정이 상품을 보유하는가 (복원·시작 시 확인). null = 조회 실패 (상태를 바꾸지 않음)
  Future<bool?> hasOwnedPurchase();

  /// 마지막 보유 조회에서 결제 대기 중인 거래가 있었는가 (Android)
  bool get hasPendingPurchase;

  /// 마지막 보유 조회가 스토어 결과를 못 받고 끝났는가 (iOS, 늦게 오면 [events] 로 옴)
  bool get isOwnershipQueryUnfinished;
}

/// 결제를 쓰지 않는 플랫폼용
class NoopProPurchaseService implements ProPurchaseService {
  const NoopProPurchaseService();

  @override
  Stream<ProPurchaseEvent> get events => const Stream<ProPurchaseEvent>.empty();

  @override
  Future<String?> loadPrice() async => null;

  @override
  bool get isProductMissing => false;

  @override
  Future<bool> buy() async => false;

  @override
  Future<bool?> hasOwnedPurchase() async => null;

  @override
  bool get hasPendingPurchase => false;

  @override
  bool get isOwnershipQueryUnfinished => false;
}
