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

  @override
  FeatureAccess build() {
    _loadSavedTier();
    return const FeatureAccess(AppTier.free);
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
