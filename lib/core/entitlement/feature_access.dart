import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 앱 등급: free 광고 있음, pro 평생 이용권 (광고 없음)
enum AppTier { free, pro }

/// 등급 판단 한 곳: 광고·PRO 기능 노출은 이 값만 봄
class FeatureAccess {
  const FeatureAccess(this.tier);

  final AppTier tier;

  bool get isAdFree => tier == AppTier.pro;

  /// 내 로고 넣기, 타구 이어 저장
  bool get hasProFeatures => tier == AppTier.pro;
}

final featureAccessProvider =
    NotifierProvider<FeatureAccessNotifier, FeatureAccess>(
      FeatureAccessNotifier.new,
    );

/// 등급 상태: 저장된 구매 결과 불러오기, 개발자 도구는 메모리 흉내만 (저장값은 안 바꿈)
class FeatureAccessNotifier extends Notifier<FeatureAccess> {
  // preferences.json: 평생 이용권 구매 확인됨
  static const String proPreferenceKey = 'isProUnlocked';

  // 개발자 도구 흉내 등급 (null: 흉내 없음)
  AppTier? _simulatedTier;
  AppTier _savedTier = AppTier.free;

  /// 저장된 등급을 다 읽은 뒤 끝남: 광고 요청 전에 기다림 (구매자에게 광고 요청 금지)
  late final Future<void> restored = _loadSavedTier();

  @override
  FeatureAccess build() {
    restored;
    return const FeatureAccess(AppTier.free);
  }

  /// 스토어가 확인한 보유 여부 저장 (구매·복원 true, 환불 false)
  Future<void> setPurchased(bool isPurchased) async {
    await restored;
    if (!ref.mounted) return;
    _savedTier = isPurchased ? AppTier.pro : AppTier.free;
    _publish();
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(proPreferenceKey, isEnabled: isPurchased);
    } catch (error) {
      AppLogger.warning(
        'feature access',
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  Future<void> _loadSavedTier() async {
    try {
      final bool isUnlocked =
          await ref
              .read(appPreferenceStoreProvider)
              .readBool(proPreferenceKey) ??
          false;
      if (!ref.mounted) return;
      _savedTier = isUnlocked ? AppTier.pro : AppTier.free;
      _publish();
    } catch (error) {
      AppLogger.warning(
        'feature access',
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 개발자 도구: 등급 흉내, null이면 원래대로
  void simulate(AppTier? tier) {
    _simulatedTier = tier;
    _publish();
  }

  void _publish() => state = FeatureAccess(_simulatedTier ?? _savedTier);
}
