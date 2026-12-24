import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';

/// 샷 단위 설정 변경 (되돌리기 지원): 부가 요소, 자르기 구간
mixin EditorShotSettingActions on Notifier<EditorState> {
  void recordUndoPoint();

  // 영상 길이 (0: 아직 모름 > 자동 구간을 건드리지 않음)
  Duration _videoDuration = Duration.zero;
  // 타구 목록이 잠시 비는 변경 중
  bool _isTrimResolvePaused = false;

  /// 영상 길이를 앎 > 어긋난 채 저장된 자동 구간 바로잡기 (저장 기준도 함께, 안 저장한 변경으로 치지 않음)
  void attachVideoDuration(Duration videoDuration) {
    _videoDuration = videoDuration;
    state = state.copyWith(
      savedContent: state.savedContent.withResolvedTrim(videoDuration),
    );
    resolveAutoTrim();
  }

  /// 자동 구간을 지금 타구·선택에서 다시 계산 (되돌리기 기록 없음, 상태가 바뀔 때마다 호출)
  void resolveAutoTrim() {
    final ShotTrimRange? current = state.trim;
    if (_isTrimResolvePaused ||
        !state.isTrimAuto ||
        current == null ||
        _videoDuration <= Duration.zero) {
      return;
    }
    final ShotTrimRange? resolved = ShotTrimRange.resolvedAutoFor(
      current,
      state.flights,
      videoDuration: _videoDuration,
      selectedFlightIndex: state.selectedFlightIndex,
    );
    if (resolved == current) return;
    setTrim(resolved, shouldRecordUndo: false, isAuto: true);
  }

  /// 여러 단계로 타구를 바꾸는 동안 계산을 미루고 끝에 1회
  void runAsOneFlightChange(void Function() change) {
    _isTrimResolvePaused = true;
    try {
      change();
    } finally {
      _isTrimResolvePaused = false;
    }
    resolveAutoTrim();
  }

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
