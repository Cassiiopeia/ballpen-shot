import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';

final editorNoticeProvider =
    NotifierProvider.autoDispose<EditorNoticeNotifier, EditorNotice?>(
      EditorNoticeNotifier.new,
    );

/// 알림 종류: 지움·복원 결과와 편집 안내 (문구는 화면이 만듦)
enum EditorNoticeKind {
  flightRemoved,
  predictionRemoved,
  pointRemoved,
  autoResultRestored,
  flightsCut,
  speedChangesWithSpacing,
  longPressToAddPoint,
  pauseToEditPoints,
  showLineToEditPoints,
}

/// 알림 내용: 종류와 그 문장에 들어갈 수
@immutable
class EditorNoticeMessage {
  const EditorNoticeMessage(this.kind, {this.number});

  final EditorNoticeKind kind;
  // flightRemoved 타구 번호(없으면 null), pointRemoved 점 번호, flightsCut 잘리는 타구 수
  final int? number;
}

/// 영상 아래 잠깐 보이는 알림: 안내 문구, 지운 뒤 되돌리기 버튼 여부 (id가 달라야 다른 알림)
@immutable
class EditorNotice {
  const EditorNotice({
    required this.id,
    required this.message,
    required this.isUndoable,
    this.actionLabel,
    this.onAction,
    this.isAtTop = false,
  });

  final int id;
  final EditorNoticeMessage message;
  // true: [되돌리기] 버튼 표시 (지운 직후)
  final bool isUndoable;
  // 되돌리기 말고 권하는 동작의 버튼 문구와 동작 (둘 다 있을 때만 버튼 표시)
  final String? actionLabel;
  final VoidCallback? onAction;
  // true: 영상 위쪽에 표시 (아래쪽 점을 가리지 않게)
  final bool isAtTop;

  @override
  bool operator ==(Object other) => other is EditorNotice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// 편집 알림 상태: 지움 알림(되돌리기), 안내, 권하는 동작(적용). 약 4초(권하는 동작은 8초) 뒤 사라짐
/// 지움 알림은 그 뒤 다른 편집이 생기면 바로 내림 (되돌리기가 엉뚱한 편집을 되돌리지 않게)
class EditorNoticeNotifier extends Notifier<EditorNotice?> {
  // 알림을 보여 주는 시간
  static const Duration noticeDuration = Duration(seconds: 4);
  // 권하는 동작 알림을 보여 주는 시간 (누를 시간이 필요함)
  static const Duration suggestionDuration = Duration(seconds: 8);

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
  void showRemoved(EditorNoticeMessage message) =>
      _show(message: message, isUndoable: true);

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

  /// 안내만 (버튼 없음)
  void showInfo(EditorNoticeMessage message, {bool isAtTop = false}) =>
      _show(message: message, isUndoable: false, isAtTop: isAtTop);

  /// 권하는 동작 알림: 버튼을 누르면 onAction 실행 > 알림 내림 (suggestionDuration 동안 표시)
  void showSuggestion({
    required EditorNoticeMessage message,
    required String actionLabel,
    required VoidCallback onAction,
  }) => _show(
    message: message,
    isUndoable: false,
    actionLabel: actionLabel,
    onAction: () {
      dismiss();
      onAction();
    },
    duration: suggestionDuration,
  );

  void _show({
    required EditorNoticeMessage message,
    required bool isUndoable,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = noticeDuration,
    bool isAtTop = false,
  }) {
    _hideTimer?.cancel();
    state = EditorNotice(
      id: _nextNoticeId++,
      message: message,
      isUndoable: isUndoable,
      actionLabel: actionLabel,
      onAction: onAction,
      isAtTop: isAtTop,
    );
    _hideTimer = Timer(duration, dismiss);
  }
}
