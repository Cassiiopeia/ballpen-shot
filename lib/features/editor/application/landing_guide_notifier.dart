import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 착지점 옮기기 안내를 아직 보여 줘야 하는지 (true 보여 줌)
final landingGuideProvider =
    NotifierProvider.autoDispose<LandingGuideNotifier, bool>(
      LandingGuideNotifier.new,
    );

/// 착지점을 한 번 끌거나 건너뛰면 저장해 다시 뜨지 않음, 그 전에 나가면 다음에 또 보임
class LandingGuideNotifier extends Notifier<bool> {
  // preferences.json: 착지점 안내를 끝냈는지 (true 끝냄, false·없음이면 보임)
  // 옛 처음 안내(hasFinishedEditorGuide)를 끝낸 사람에게도 한 번 보이게 새 키
  static const String hasFinishedPreferenceKey = 'hasFinishedLandingGuide';
  static const String _logTag = 'landing guide';

  /// 처음 안내 다시 보기 (설정): 끝냄 표시 해제, 저장 실패면 false
  static Future<bool> tryRequestReplay(AppPreferenceStore store) async {
    try {
      await store.writeBool(hasFinishedPreferenceKey, isEnabled: false);
      return true;
    } catch (error) {
      _logFailure('reset', error);
      return false;
    }
  }

  @override
  bool build() {
    _load();
    return false;
  }

  /// 착지점을 옮김·건너뛰기: 안내를 내리고 저장
  Future<void> finish() async {
    if (!state) return;
    state = false;
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(hasFinishedPreferenceKey, isEnabled: true);
    } catch (error) {
      _logFailure('save', error);
    }
  }

  /// 읽기 실패는 끝낸 것으로 (실패가 이어질 때 매번 뜨지 않게)
  Future<void> _load() async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      if (await store.readBool(hasFinishedPreferenceKey) ?? false) return;
      if (ref.mounted) state = true;
    } catch (error) {
      _logFailure('load', error);
    }
  }

  static void _logFailure(String action, Object error) => AppLogger.warning(
    _logTag,
    '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );
}
