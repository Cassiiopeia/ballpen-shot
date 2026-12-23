import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/pro/domain/pro_purchase_service.dart';

/// 스토어 일회성 상품 `ballpen_pro_unlock` 결제 (Play 일회성, App Store 비소모성)
/// 흐름: 구매 스트림 구독(생성 즉시) > 상품 조회 > 결제 창 > 구매 확인(Android acknowledge, iOS finish)
/// 보유 조회: Android 는 보유 내역 조회, iOS 는 StoreKit 2 currentEntitlements 복원 (로그인 창 없음, 환불 제외)
class StoreProPurchaseService implements ProPurchaseService {
  StoreProPurchaseService({required this.isAndroid, InAppPurchase? store})
    : _store = store ?? InAppPurchase.instance {
    _subscription = _store.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: (Object error) =>
          AppLogger.warning(_logTag, 'purchase stream error', error: error),
    );
  }

  // 두 스토어에 같은 ID (App Store 는 계정 전체에서 유일해야 해 앱 이름을 붙임)
  static const String productId = 'ballpen_pro_unlock';
  static const String _logTag = 'pro';

  // 복원 응답 뒤 복원 거래가 스트림으로 늦게 도착할 여유 (iOS)
  static const Duration _restoreSettleDuration = Duration(milliseconds: 600);

  final bool isAndroid;
  final InAppPurchase _store;
  final StreamController<ProPurchaseEvent> _events =
      StreamController<ProPurchaseEvent>.broadcast();
  late final StreamSubscription<List<PurchaseDetails>> _subscription;
  ProductDetails? _product;

  // 겹친 보유 조회(시작·복귀·복원)는 결과를 함께 씀
  Future<bool?>? _ownedQuery;

  // iOS 보유 조회 중 도착한 복원 거래 (조회 결과로만 쓰고 이벤트로 보내지 않음)
  List<PurchaseDetails>? _restoredDuringQuery;

  @override
  Stream<ProPurchaseEvent> get events => _events.stream;

  @override
  bool get isProductMissing => _isProductMissing;
  bool _isProductMissing = false;

  @override
  bool get hasPendingPurchase => _hasPendingPurchase;
  bool _hasPendingPurchase = false;

  @override
  Future<String?> loadPrice() async => (await _loadProduct())?.price;

  /// 상품 정보 1회 조회 후 보관. 실패하면 다음 호출에서 다시 시도
  Future<ProductDetails?> _loadProduct() async {
    final ProductDetails? cached = _product;
    if (cached != null) return cached;
    try {
      if (!await _store.isAvailable()) return null;
      final ProductDetailsResponse response = await _store.queryProductDetails(
        <String>{productId},
      );
      // 오류 없는 "없음" 응답만 미등록으로 판단 (오프라인은 error 가 채워짐)
      _isProductMissing =
          response.error == null && response.notFoundIDs.contains(productId);
      if (response.productDetails.isEmpty) {
        // 상품 미등록·유료 앱 계약 미서명도 여기
        AppLogger.warning(
          _logTag,
          'product query empty : code=${response.error?.code} notFound=${response.notFoundIDs.join(",")}',
        );
        return null;
      }
      return _product = response.productDetails.first;
    } catch (error) {
      AppLogger.warning(_logTag, 'product query threw', error: error);
      return null;
    }
  }

  @override
  Future<bool> buy() async {
    final ProductDetails? product = await _loadProduct();
    if (product == null) return false;
    try {
      final bool isStarted = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      AppLogger.info(_logTag, 'purchase started : launched=$isStarted');
      if (isStarted) return true;
    } catch (error) {
      AppLogger.warning(_logTag, 'purchase start threw', error: error);
    }
    // 이미 산 계정은 Play 가 결제 창 대신 거절함 > 보유 조회로 확정
    if (await hasOwnedPurchase() ?? false) {
      _events.add(const ProOwned());
      return true;
    }
    return false;
  }

  @override
  Future<bool?> hasOwnedPurchase() =>
      _ownedQuery ??= (isAndroid ? _queryAndroidOwned() : _queryIosOwned())
          .whenComplete(() => _ownedQuery = null);

  /// Android: 대상 상품이 purchased 로 있으면 보유 (미확인이면 확인까지). 조회 실패는 null
  Future<bool?> _queryAndroidOwned() async {
    try {
      if (!await _store.isAvailable()) return null;
      final QueryPurchaseDetailsResponse response = await _store
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases();
      _hasPendingPurchase = response.pastPurchases.any(
        (GooglePlayPurchaseDetails purchase) =>
            purchase.productID == productId &&
            purchase.status == PurchaseStatus.pending,
      );
      final List<GooglePlayPurchaseDetails> owned = response.pastPurchases
          .where(
            (GooglePlayPurchaseDetails purchase) =>
                purchase.productID == productId &&
                purchase.status == PurchaseStatus.purchased,
          )
          .toList();
      // 3일 안에 확인하지 않으면 Play 가 자동 환불
      for (final GooglePlayPurchaseDetails purchase in owned) {
        await _complete(purchase);
      }
      if (owned.isEmpty && response.error != null) {
        AppLogger.warning(
          _logTag,
          'owned query failed : code=${response.error?.code}',
        );
        return null;
      }
      AppLogger.info(_logTag, 'owned query done : owned=${owned.isNotEmpty}');
      return owned.isNotEmpty;
    } catch (error) {
      AppLogger.warning(_logTag, 'owned query threw', error: error);
      return null;
    }
  }

  /// iOS: 복원 요청 > 도착한 복원 거래 수집 > 대상 상품이 있으면 보유. 실패이고 없으면 null
  Future<bool?> _queryIosOwned() async {
    final List<PurchaseDetails> restored = <PurchaseDetails>[];
    Object? restoreError;
    try {
      if (!await _store.isAvailable()) return null;
      _restoredDuringQuery = restored;
      await _store.restorePurchases();
      await Future<void>.delayed(_restoreSettleDuration);
    } catch (error) {
      restoreError = error;
    } finally {
      _restoredDuringQuery = null;
    }
    final bool isOwned = restored.any(
      (PurchaseDetails purchase) => purchase.productID == productId,
    );
    if (!isOwned && restoreError != null) {
      AppLogger.warning(_logTag, 'owned query failed', error: restoreError);
      return null;
    }
    AppLogger.info(_logTag, 'owned query done : owned=$isOwned');
    return isOwned;
  }

  /// 상태별 처리: 구매 확인·완료 > 이벤트. 상품 ID 가 빈 결과는 결제 창이 끝난 결과(취소·오류)
  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final PurchaseDetails purchase in purchases) {
      if (purchase.productID != productId && purchase.productID.isNotEmpty) {
        continue;
      }
      AppLogger.info(
        _logTag,
        'purchase update : status=${purchase.status.name}',
      );
      // iOS 는 완료 처리하지 않은 거래를 실행마다 다시 보냄
      if (!isAndroid) await _complete(purchase);
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _events.add(const ProPurchasePending());
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          // 상품 ID 없는 성공 결과는 구매 정보가 없음 > 보유 조회로 확정
          if (purchase.productID.isEmpty) {
            await _emitOwnedIfOwned();
          } else if (_restoredDuringQuery case final List<PurchaseDetails> list
              when purchase.status == PurchaseStatus.restored) {
            list.add(purchase);
          } else {
            if (isAndroid) await _complete(purchase);
            _events.add(const ProOwned());
          }
        case PurchaseStatus.canceled:
          _events.add(const ProPurchaseCancelled());
        case PurchaseStatus.error:
          final String message = purchase.error?.message ?? 'unknown';
          if (message.contains('itemAlreadyOwned')) {
            await _emitOwnedIfOwned();
          } else {
            AppLogger.warning(_logTag, 'purchase failed : reason=$message');
            _events.add(ProPurchaseFailed(message));
          }
      }
    }
  }

  Future<void> _emitOwnedIfOwned() async {
    final bool isOwned = await hasOwnedPurchase() ?? false;
    _events.add(
      isOwned ? const ProOwned() : const ProPurchaseFailed('not_owned'),
    );
  }

  /// 구매 확인(Android acknowledge) 또는 거래 완료(iOS finish). 실패하면 다음 조회에서 재시도
  Future<void> _complete(PurchaseDetails purchase) async {
    if (!purchase.pendingCompletePurchase) return;
    try {
      // InAppPurchase.completePurchase 는 Android 응답 코드를 버림 > 플랫폼 직접 호출
      final InAppPurchasePlatform platform = InAppPurchasePlatform.instance;
      if (platform is! InAppPurchaseAndroidPlatform) {
        await _store.completePurchase(purchase);
        return;
      }
      final BillingResponse code = (await platform.completePurchase(
        purchase,
      )).responseCode;
      if (code != BillingResponse.ok) {
        AppLogger.warning(_logTag, 'acknowledge failed : code=${code.name}');
      }
    } catch (error) {
      AppLogger.warning(_logTag, 'complete purchase threw', error: error);
    }
  }

  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_events.close());
  }
}
