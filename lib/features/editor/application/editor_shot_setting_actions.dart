import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';

/// 샷 단위 설정 변경 (되돌리기 지원): 부가 요소, 자르기 구간
mixin EditorShotSettingActions on Notifier<EditorState> {
  void recordUndoPoint();

  /// 부가 요소 일부 변경 (되돌리기 1회, 바뀐 게 없으면 기록 안 함)
  /// shouldRecordUndo: 끌기·입력 중 갱신이면 false (시작에 recordUndoPoint 1회)
  void updateOverlay(
    ShotOverlay Function(ShotOverlay current) change, {
    bool shouldRecordUndo = true,
  }) {
    final ShotOverlay nextOverlay = change(state.overlay);
    if (nextOverlay == state.overlay) return;
    if (shouldRecordUndo) recordUndoPoint();
    state = state.copyWith(overlay: nextOverlay);
  }

  /// 자르기 구간 변경 (null: 전체, 되돌리기 1회, 바뀐 게 없으면 기록 안 함)
  /// shouldRecordUndo: 끌기 중 갱신이면 false (시작에 recordUndoPoint 1회)
  /// isAuto: 고른 타구에서 자동으로 정한 구간 (직접 고른 구간은 false)
  void setTrim(
    ShotTrimRange? nextTrim, {
    bool shouldRecordUndo = true,
    bool isAuto = false,
  }) {
    final bool isNextAuto = isAuto && nextTrim != null;
    if (nextTrim == state.trim && isNextAuto == state.isTrimAuto) return;
    if (shouldRecordUndo) recordUndoPoint();
    state = state.copyWith(trim: () => nextTrim, isTrimAuto: isNextAuto);
  }
}
