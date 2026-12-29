import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/ad_unit_ids.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/ads/application/ad_gateway.dart';
import 'package:ballpen_shot/features/ads/data/google_ad_gateway.dart';
import 'package:ballpen_shot/features/ads/domain/ad_ledger.dart';
import 'package:ballpen_shot/features/ads/domain/ad_policy.dart';

/// 플랫폼 기본 광고 통로 (Android·iOS만)
AdGateway createDefaultAdGateway() =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS)
    ? GoogleAdGateway()
    : const NoAdGateway();

final adGatewayProvider = Provider<AdGateway>(
  (Ref ref) => createDefaultAdGateway(),
);

final adCoordinatorProvider = NotifierProvider<AdCoordinator, AdLedger>(
  AdCoordinator.new,
);

/// 광고 흐름: 기록 저장 + 규칙 판정 + 통로 호출 (화면은 이것만 부름)
class AdCoordinator extends Notifier<AdLedger> {
  // preferences.json: 광고 노출 기록 (JSON 문자열)
  static const String ledgerPreferenceKey = 'adLedger';

  late final Future<void> _restored = _restore();
  // 첫 화면 뒤 광고 받아 두기 예약
  Timer? _warmUpTimer;
  // 저장을 끝냈고 아직 복귀 화면에 광고 기회를 주지 않음
  bool _isReturnAdPending = false;
  // 저장 대기 광고 안내 창이 떠 있음 (별점 요청이 다른 창과 구분)
  bool _isSaveAdIntroOpen = false;
  bool get isSaveAdIntroOpen => _isSaveAdIntroOpen;

  void markSaveAdIntro({required bool isOpen}) => _isSaveAdIntroOpen = isOpen;

  @override
  AdLedger build() {
    ref.onDispose(() => _warmUpTimer?.cancel());
    _restored;
    return const AdLedger();
  }

  Future<void> _restore() async {
    try {
      final String? saved = await ref
          .read(appPreferenceStoreProvider)
          .readString(ledgerPreferenceKey);
      if (saved == null || !ref.mounted) return;
      state = AdLedger.fromJson(jsonDecode(saved) as Map<String, Object?>);
    } catch (error) {
      AppLogger.warning(
        'ads',
        'ledger load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  Future<void> _update(AdLedger next) async {
    state = next;
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(ledgerPreferenceKey, jsonEncode(next.toJson()));
    } catch (error) {
      AppLogger.warning(
        'ads',
        'ledger save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  bool get _isAdFree => ref.read(featureAccessProvider).isAdFree;

  /// 광고 기록과 저장된 등급을 모두 읽을 때까지
  Future<void> get _ready async {
    await Future.wait(<Future<void>>[
      _restored,
      ref.read(featureAccessProvider.notifier).restored,
    ]);
  }

  AdGateway get _gateway => ref.read(adGatewayProvider);

  /// 다음에 쓸 광고 받아 두기. 첫 저장 전에는 SDK를 시작하지 않음 (첫 실행 속도·동의 창)
  Future<void> warmUp() async {
    await _ready;
    if (!ref.mounted || _isAdFree || state.completedSaveCount == 0) return;
    unawaited(_gateway.preload(AdPlacement.saveRewardedInterstitial));
    unawaited(_gateway.preload(AdPlacement.returnInterstitial));
  }

  /// 첫 화면·첫 분석을 늦추지 않게 잠시 뒤에 받아 둠
  void scheduleWarmUp({Duration delay = const Duration(seconds: 4)}) {
    _warmUpTimer?.cancel();
    _warmUpTimer = Timer(delay, () => unawaited(warmUp()));
  }

  /// 저장을 눌렀을 때: 적립분은 여기서 1회 사용, 광고를 권할 수 있으면 true
  Future<bool> takeSaveAdOffer() async {
    await _ready;
    switch (AdPolicy.decideSave(state, isAdFree: _isAdFree)) {
      case SaveAdDecision.none:
        return false;
      case SaveAdDecision.useCredit:
        await _update(
          state.copyWith(adFreeSaveCredits: state.adFreeSaveCredits - 1),
        );
        return false;
      case SaveAdDecision.offer:
        return _gateway.isReady(AdPlacement.saveRewardedInterstitial);
    }
  }

  /// 광고 표시: 끝까지 보면 광고 없는 저장 적립
  Future<void> showSaveAd() =>
      _showRewarded(AdPlacement.saveRewardedInterstitial);

  /// 저장 성공 기록만 (동의·추적 창이 완료 화면을 덮지 않게 광고 받기는 시트를 닫은 뒤 warmUp)
  Future<void> noteSaveCompleted() async {
    await _restored;
    await _update(
      state.copyWith(completedSaveCount: state.completedSaveCount + 1),
    );
    _isReturnAdPending = true;
  }

  /// 완성 화면·편집 화면을 떠나 보관함으로 돌아온 뒤 한 번
  Future<void> showReturnAdIfPending() async {
    if (!_isReturnAdPending) return;
    _isReturnAdPending = false;
    await _ready;
    if (!ref.mounted) return;
    final DateTime now = DateTime.now();
    if (!AdPolicy.canShowReturnAd(state, now, isAdFree: _isAdFree)) return;
    final AdShowResult shown = await _gateway.show(
      AdPlacement.returnInterstitial,
    );
    if (shown.isShown) await _update(AdPolicy.noteReturnAdShown(state, now));
    unawaited(_gateway.preload(AdPlacement.returnInterstitial));
  }

  /// 설정에서 직접 보기: 광고를 받지 못하면 false
  Future<bool> watchOptInAd() async {
    await _ready;
    if (_isAdFree) return false;
    await _gateway.preload(AdPlacement.optInRewarded);
    if (!_gateway.isReady(AdPlacement.optInRewarded)) return false;
    await _showRewarded(AdPlacement.optInRewarded);
    return true;
  }

  Future<void> _showRewarded(AdPlacement placement) async {
    final AdShowResult shown = await _gateway.show(placement);
    if (shown.isShown) {
      await _update(
        state.copyWith(
          lastFullScreenAdAt: DateTime.now(),
          adFreeSaveCredits: shown.isRewarded
              ? state.adFreeSaveCredits + AdPolicy.rewardedSaveCredits
              : state.adFreeSaveCredits,
        ),
      );
    }
    unawaited(_gateway.preload(placement));
  }

  /// 개발자 도구: 시험 광고를 지금 받아서 띄움 (보상 규칙은 실제와 같음)
  Future<bool> showNow(AdPlacement placement) async {
    await _restored;
    await _gateway.preload(placement);
    if (!_gateway.isReady(placement)) return false;
    if (placement == AdPlacement.returnInterstitial) {
      await _gateway.show(placement);
    } else {
      await _showRewarded(placement);
    }
    return true;
  }

  /// 개발자 도구: 기록 초기화, 저장 횟수 지정
  Future<void> resetLedger([AdLedger ledger = const AdLedger()]) async {
    await _restored;
    await _update(ledger);
  }
}
