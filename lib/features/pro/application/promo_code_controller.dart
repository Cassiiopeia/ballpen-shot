import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/data/store_promo_code_redemption.dart';
import 'package:ballpen_shot/features/pro/domain/promo_code_redemption.dart';

/// 코드 입력 흐름의 상태
enum PromoCodeStatus {
  idle,
  // 스토어 코드 화면을 열고 돌아오기를 기다림
  waiting,
  // 돌아온 뒤 보유 조회 중
  checking,
  // 코드로 PRO 가 열림
  opened,
  notApplied,
  checkFailed,
  unsupportedSystem,
  openFailed,
}

final promoCodeRedemptionProvider = Provider<PromoCodeRedemption>(
  (Ref ref) =>
      StorePromoCodeRedemption(isAndroid: !kIsWeb && Platform.isAndroid),
);

final promoCodeProvider =
    NotifierProvider<PromoCodeController, PromoCodeStatus>(
      PromoCodeController.new,
    );

/// 코드 화면 열기 > 복귀 또는 시트 닫힘 때 보유 조회(시간 제한, 한 번만) > 열림 / 적용된 코드 없음
/// 결제 기록이 늦게 도착해도 PRO 가 되면 열림으로 바뀜
class PromoCodeController extends Notifier<PromoCodeStatus> {
  static const String _logTag = 'pro';

  // 돌아온 뒤 확인을 이어 가는 시간과 다시 묻는 간격
  static const Duration checkTimeout = Duration(seconds: 10);
  static const Duration checkInterval = Duration(seconds: 2);

  @override
  PromoCodeStatus build() {
    final AppLifecycleListener listener = AppLifecycleListener(
      onResume: () => unawaited(_checkAfterReturn()),
    );
    ref.onDispose(listener.dispose);
    ref.listen<bool>(
      featureAccessProvider.select((FeatureAccess access) => access.isPro),
      (_, bool isPro) {
        if (isPro && _isExpectingPurchase) state = PromoCodeStatus.opened;
      },
    );
    return PromoCodeStatus.idle;
  }

  bool get _isExpectingPurchase => switch (state) {
    PromoCodeStatus.waiting ||
    PromoCodeStatus.checking ||
    PromoCodeStatus.notApplied ||
    PromoCodeStatus.checkFailed => true,
    _ => false,
  };

  Future<void> start({String? code}) async {
    // 앱이 화면을 넘기기 전에 대기 상태가 되어야 복귀를 놓치지 않음
    state = PromoCodeStatus.waiting;
    final PromoRedeemStart redeemStart = await ref
        .read(promoCodeRedemptionProvider)
        .open(code: code);
    AppLogger.info(_logTag, 'redeem screen : ${redeemStart.name}');
    if (!ref.mounted) return;
    switch (redeemStart) {
      case PromoRedeemStart.opened:
        return;
      case PromoRedeemStart.closed:
        // 복귀 신호가 먼저 시작했으면 대기 상태가 아니어서 다시 하지 않음
        await _checkAfterReturn();
      case PromoRedeemStart.unsupportedSystem:
        state = PromoCodeStatus.unsupportedSystem;
      case PromoRedeemStart.failed:
        state = PromoCodeStatus.openFailed;
    }
  }

  /// 안내를 본 뒤 (PRO 시트를 닫을 때): 스토어 응답을 기다리는 중이면 유지
  void clearNotice() {
    if (state == PromoCodeStatus.waiting || state == PromoCodeStatus.checking) {
      return;
    }
    state = PromoCodeStatus.idle;
  }

  Future<void> _checkAfterReturn() async {
    if (state != PromoCodeStatus.waiting) return;
    state = PromoCodeStatus.checking;
    bool? isOwned;
    final Completer<void> deadline = Completer<void>();
    final Timer deadlineTimer = Timer(checkTimeout, deadline.complete);
    // 보유가 확인되거나 시간이 다 될 때까지 다시 물음 (늦게 도착하는 코드 적용 대비)
    Future<void> queryUntilOwned() async {
      while (ref.mounted &&
          state == PromoCodeStatus.checking &&
          !deadline.isCompleted) {
        isOwned = await ref.read(proPurchaseProvider.notifier).syncOwnership();
        if (isOwned ?? false) return;
        await Future.any(<Future<void>>[
          Future<void>.delayed(checkInterval),
          deadline.future,
        ]);
      }
    }

    await Future.any(<Future<void>>[queryUntilOwned(), deadline.future]);
    deadlineTimer.cancel();
    if (!ref.mounted || state != PromoCodeStatus.checking) return;
    state = switch (isOwned) {
      true => PromoCodeStatus.opened,
      false => PromoCodeStatus.notApplied,
      null => PromoCodeStatus.checkFailed,
    };
  }
}
