import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 설정 "자동 자르기" (기본 켬): 분석이 끝난 샷에 자동 구간을 적용할지
final autoTrimSettingProvider =
    AsyncNotifierProvider<AutoTrimSettingNotifier, bool>(
      AutoTrimSettingNotifier.new,
    );

class AutoTrimSettingNotifier extends AsyncNotifier<bool> {
  // preferences.json: 분석 뒤 자동 자르기 (true: 적용)
  static const String preferenceKey = 'autoTrimEnabled';
  static const String _logTag = 'auto trim setting';

  /// 저장값, 없거나 읽지 못하면 켬
  @override
  Future<bool> build() async {
    try {
      return await ref
              .read(appPreferenceStoreProvider)
              .readBool(preferenceKey) ??
          true;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return true;
    }
  }

  /// 켜고 끄기: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> setEnabled({required bool isEnabled}) async {
    state = AsyncData<bool>(isEnabled);
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(preferenceKey, isEnabled: isEnabled);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
