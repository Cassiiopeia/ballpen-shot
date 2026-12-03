import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';

/// 설정값 저장소: 웹은 메모리, 앱은 앱 지원 폴더 파일 (시험에서는 메모리로 교체)
final appPreferenceStoreProvider = Provider<AppPreferenceStore>((Ref ref) {
  if (kIsWeb) return MemoryAppPreferenceStore();
  return FileAppPreferenceStore(
    resolveDirectory: getApplicationSupportDirectory,
  );
});

/// 디버그 모드: 켜면 편집 화면에 분석 판단값 표시, 개발자 도구 분석 탭에서 켬·끔 (#58, #89)
enum DebugMode {
  disabled,
  enabled;

  bool get isEnabled => this == DebugMode.enabled;

  static DebugMode fromEnabled({required bool isEnabled}) =>
      isEnabled ? DebugMode.enabled : DebugMode.disabled;
}

final debugModeProvider = NotifierProvider<DebugModeNotifier, DebugMode>(
  DebugModeNotifier.new,
);

/// 디버그 모드 켬 여부 (화면은 이것만 봄)
/// 개발 도구를 쓸 수 없는 빌드(스토어)는 저장값이 켜져 있어도 항상 꺼짐
final isDebugModeEnabledProvider = Provider<bool>(
  (Ref ref) =>
      AppBuildFlavor.canUseDevTools && ref.watch(debugModeProvider).isEnabled,
);

/// 디버그 모드 상태: 기본 꺼짐 > 저장값 불러오기, 바꾸면 바로 저장
class DebugModeNotifier extends Notifier<DebugMode> {
  // preferences.json: 디버그 모드 (true 켬, false 끔)
  static const String debugModePreferenceKey = 'isDebugModeEnabled';

  // 로그 접두사
  static const String _logTag = 'debug mode';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;

  @override
  DebugMode build() {
    _loadSavedPreference();
    return DebugMode.disabled;
  }

  Future<void> _loadSavedPreference() async {
    try {
      final bool? isSavedEnabled = await ref
          .read(appPreferenceStoreProvider)
          .readBool(debugModePreferenceKey);
      if (isSavedEnabled == null || _hasUserChanged || !ref.mounted) return;
      state = DebugMode.fromEnabled(isEnabled: isSavedEnabled);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 켬·끔 변경: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> setEnabled({required bool isEnabled}) async {
    _hasUserChanged = true;
    state = DebugMode.fromEnabled(isEnabled: isEnabled);
    AppLogger.info(_logTag, 'changed : ${state.name}');
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(debugModePreferenceKey, isEnabled: isEnabled);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
