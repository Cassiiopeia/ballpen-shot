import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';

final editorNoticeProvider =
    NotifierProvider.autoDispose<EditorNoticeNotifier, EditorNotice?>(
      EditorNoticeNotifier.new,
    );

/// 영상 아래 잠깐 보이는 알림: 안내 문구, 지운 뒤 되돌리기 버튼 여부 (id가 달라야 다른 알림)
@immutable
class EditorNotice {
  const EditorNotice({
    required this.id,
    required this.message,
    required this.isUndoable,
  });

  final int id;
  final String message;
  // true: [되돌리기] 버튼 표시 (지운 직후)
  final bool isUndoable;

  @override
  bool operator ==(Object other) => other is EditorNotice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// 편집 알림 상태: 지움 알림(되돌리기), 처음 한 번 안내. 약 4초 뒤 사라짐
/// 지움 알림은 그 뒤 다른 편집이 생기면 바로 내림 (되돌리기가 엉뚱한 편집을 되돌리지 않게)
class EditorNoticeNotifier extends Notifier<EditorNotice?> {
  // 알림을 보여 주는 시간
  static const Duration noticeDuration = Duration(seconds: 4);
  // preferences.json: 선 누르기 안내를 이미 보여 줬는지 (true 보여 줌)
  static const String flightTapHintPreferenceKey = 'hasSeenFlightTapHint';
  static const String flightTapHintMessage = '선을 눌러 고르고 지울 수 있어요';

  // 로그 접두사
  static const String _logTag = 'editor notice';

  Timer? _hideTimer;
  int _nextNoticeId = 0;

  @override
  EditorNotice? build() {
    ref.onDispose(() => _hideTimer?.cancel());
    // 지움 알림 뒤 타구·스타일이 또 바뀌면 되돌리기 알림 내림
    ref.listen<(Object, Object, Object?)>(
      editorProvider.select(
        (EditorState editorState) => (
          editorState.flights,
          editorState.style,
          editorState.selectedPresetId,
        ),
      ),
      (_, _) {
        if (state?.isUndoable ?? false) dismiss();
      },
    );
    return null;
  }

  /// 지움 알림 표시: 호출은 지운 직후 (지우기 자체의 상태 변경 뒤)
  void showRemoved(String message) => _show(message: message, isUndoable: true);

  /// 알림 내림
  void dismiss() {
    _hideTimer?.cancel();
    state = null;
  }

  /// 지운 것 되돌리기 > 알림 내림
  void undoRemoval() {
    ref.read(editorProvider.notifier).undo();
    dismiss();
  }

  /// 선 누르기 안내: 처음 한 번만 (표시 전에 저장해 다시 안 뜸, 저장소 실패 시 보여 주지 않음)
  Future<void> showFlightTapHintOnce() async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      if (await store.readBool(flightTapHintPreferenceKey) ?? false) return;
      await store.writeBool(flightTapHintPreferenceKey, isEnabled: true);
      if (!ref.mounted) return;
      _show(message: flightTapHintMessage, isUndoable: false);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'hint preference failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  void _show({required String message, required bool isUndoable}) {
    _hideTimer?.cancel();
    state = EditorNotice(
      id: _nextNoticeId++,
      message: message,
      isUndoable: isUndoable,
    );
    _hideTimer = Timer(noticeDuration, dismiss);
  }
}
