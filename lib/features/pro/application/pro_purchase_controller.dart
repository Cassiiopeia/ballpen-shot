import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/data/store_pro_purchase_service.dart';
import 'package:ballpen_shot/features/pro/domain/pro_purchase_service.dart';

final proPurchaseServiceProvider = Provider<ProPurchaseService>((Ref ref) {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
    return const NoopProPurchaseService();
  }
  final StoreProPurchaseService service = StoreProPurchaseService(
    isAndroid: Platform.isAndroid,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// PRO 진입점 노출 여부: 구매자는 항상, 그 외는 스토어에 상품이 없다고 확인되면 숨김
final isProOfferedProvider = Provider<bool>((Ref ref) {
  final FeatureAccess access = ref.watch(featureAccessProvider);
  return access.isPro || access.isProOffered;
});

/// 구매 화면이 보여 줄 안내
enum ProNotice {
  none,
  pending,
  failed,
  restoreNotFound,
  restoreFailed,
  restoreChecking,
}

/// 구매 화면 상태
@immutable
class ProPurchaseState {
  const ProPurchaseState({
    this.price,
    this.isProductMissing = false,
    this.isPriceLoading = false,
    this.isBusy = false,
    this.isPending = false,
    this.notice = ProNotice.none,
  });

  // 스토어가 준 현지화 가격 (null: 못 읽음)
  final String? price;
  // 스토어에 상품이 없음 (조회 성공, notFound)
  final bool isProductMissing;
  final bool isPriceLoading;
  // 결제 창·복원 진행 중
  final bool isBusy;
  // 결제 대기 중인 거래가 있음 (시트를 다시 열어도 유지)
  final bool isPending;
  final ProNotice notice;

  ProPurchaseState copyWith({
    String? price,
    bool? isProductMissing,
    bool? isPriceLoading,
    bool? isBusy,
    bool? isPending,
    ProNotice? notice,
  }) => ProPurchaseState(
    price: price ?? this.price,
    isProductMissing: isProductMissing ?? this.isProductMissing,
    isPriceLoading: isPriceLoading ?? this.isPriceLoading,
    isBusy: isBusy ?? this.isBusy,
    isPending: isPending ?? this.isPending,
    notice: notice ?? this.notice,
  );
}

final proPurchaseProvider =
    NotifierProvider<ProPurchaseController, ProPurchaseState>(
      ProPurchaseController.new,
    );

/// 구매 흐름: 시작·복귀 때 보유 확인(환불 반영) > 구매·복원 > 등급 저장
class ProPurchaseController extends Notifier<ProPurchaseState> {
  AppLifecycleListener? _lifecycleListener;

  ProPurchaseService get _service => ref.read(proPurchaseServiceProvider);

  @override
  ProPurchaseState build() {
    final ProPurchaseService service = ref.watch(proPurchaseServiceProvider);
    final StreamSubscription<ProPurchaseEvent> subscription = service.events
        .listen((ProPurchaseEvent event) => unawaited(_onEvent(event)));
    _lifecycleListener = AppLifecycleListener(
      onResume: () => unawaited(syncOwnership()),
    );
    ref.onDispose(() {
      unawaited(subscription.cancel());
      _lifecycleListener?.dispose();
    });
    return const ProPurchaseState();
  }

  /// 상품 조회 결과 반영 (시작·복귀마다: 뒤늦게 등록한 상품도 열림)
  Future<void> _refreshProduct() async {
    final String? price = await _service.loadPrice();
    if (!ref.mounted) return;
    state = state.copyWith(
      price: price,
      isProductMissing: _service.isProductMissing,
    );
    _reportProduct();
  }

  /// 상품 유무를 등급 판단에 알림 (없다고 확인되면 제한을 두지 않음)
  void _reportProduct() => ref
      .read(featureAccessProvider.notifier)
      .setProductMissing(isMissing: _service.isProductMissing);

  /// 스토어 보유 여부를 등급에 반영. 조회 실패(오프라인)는 저장된 등급 유지
  Future<bool?> syncOwnership() async {
    unawaited(_refreshProduct());
    final bool? isOwned = await _service.hasOwnedPurchase();
    if (isOwned != null && ref.mounted) {
      await ref.read(featureAccessProvider.notifier).setPurchased(isOwned);
      if (ref.mounted) {
        state = state.copyWith(isPending: _service.hasPendingPurchase);
      }
    }
    return isOwned;
  }

  /// 구매 화면을 열 때: 이전 안내를 지우고 가격 읽기
  Future<void> loadPrice() async {
    state = state.copyWith(
      notice: ProNotice.none,
      isBusy: false,
      isPriceLoading: true,
    );
    final String? price = await _service.loadPrice();
    if (!ref.mounted) return;
    state = state.copyWith(
      price: price,
      isPriceLoading: false,
      isProductMissing: _service.isProductMissing,
    );
    _reportProduct();
  }

  Future<void> buy() async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true, notice: ProNotice.none);
    final bool isStarted = await _service.buy();
    if (!ref.mounted || isStarted) return;
    state = state.copyWith(isBusy: false, notice: ProNotice.failed);
  }

  Future<void> restore() async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true, notice: ProNotice.none);
    final bool? isOwned = await syncOwnership();
    if (!ref.mounted) return;
    state = state.copyWith(
      isBusy: false,
      notice: switch (isOwned) {
        true => ProNotice.none,
        false => ProNotice.restoreNotFound,
        null when _service.isOwnershipQueryUnfinished =>
          ProNotice.restoreChecking,
        null => ProNotice.restoreFailed,
      },
    );
  }

  Future<void> _onEvent(ProPurchaseEvent event) async {
    switch (event) {
      case ProOwned():
        await ref.read(featureAccessProvider.notifier).setPurchased(true);
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            isPending: false,
            notice: ProNotice.none,
          );
        }
      case ProPurchasePending():
        state = state.copyWith(isBusy: false, isPending: true);
      case ProPurchaseCancelled():
        state = state.copyWith(isBusy: false);
      case ProPurchaseFailed():
        state = state.copyWith(
          isBusy: false,
          isPending: false,
          notice: ProNotice.failed,
        );
    }
  }
}
