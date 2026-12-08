import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 처음 안내 단계: play 재생해 대조, selectLine 선 고르기, save 저장
enum EditorGuideStep { play, selectLine, save }

/// 편집 화면 처음 안내의 지금 단계 (null = 안내 없음)
final editorGuideProvider =
    NotifierProvider.autoDispose<EditorGuideNotifier, EditorGuideStep?>(
      EditorGuideNotifier.new,
    );

/// 끝내거나 건너뛰면 저장해 다시 뜨지 않음, 그 전에 나가면 다음에 처음부터
class EditorGuideNotifier extends Notifier<EditorGuideStep?> {
  // preferences.json: 편집 처음 안내를 끝냈는지 (true 끝냄, false·없음이면 다시 보임)
  static const String hasFinishedPreferenceKey = 'hasFinishedEditorGuide';
  static const String _logTag = 'editor guide';

  /// 처음 안내 다시 보기 (설정): 끝냄 표시 해제 > 다음 편집 화면에서 처음부터, 저장 실패면 false
  static Future<bool> tryRequestReplay(AppPreferenceStore store) async {
    try {
      await store.writeBool(hasFinishedPreferenceKey, isEnabled: false);
      return true;
    } catch (error) {
      _logFailure('reset', FailureReasonClassifier.classify(error), error);
      return false;
    }
  }

  @override
  EditorGuideStep? build() {
    _loadFirstStep();
    return null;
  }

  /// 사용자가 한 행동 > 그 단계 다음으로 (앞 단계를 건너뛴 행동도 인정)
  void completeStep(EditorGuideStep completedStep) {
    final EditorGuideStep? currentStep = state;
    if (currentStep == null || completedStep.index < currentStep.index) return;
    if (completedStep == EditorGuideStep.values.last) {
      finish();
      return;
    }
    state = EditorGuideStep.values[completedStep.index + 1];
  }

  /// 건너뛰기·마지막 행동: 안내를 내리고 저장
  Future<void> finish() async {
    if (state == null) return;
    state = null;
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(hasFinishedPreferenceKey, isEnabled: true);
    } catch (error) {
      _logFailure('save', FailureReasonClassifier.classify(error), error);
    }
  }

  /// 읽기 실패는 끝낸 것으로 (실패가 이어질 때 매번 뜨지 않게)
  Future<void> _loadFirstStep() async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      if (await store.readBool(hasFinishedPreferenceKey) ?? false) return;
      if (ref.mounted) state = EditorGuideStep.play;
    } catch (error) {
      _logFailure('load', FailureReasonClassifier.classify(error), error);
    }
  }

  static void _logFailure(String action, FailureReason reason, Object error) =>
      AppLogger.warning(
        _logTag,
        '$action failed : reason=${reason.name}',
        error: error,
      );
}
