import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/application/auto_trim_setting.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';

/// 샷 단위 설정 변경 (되돌리기 지원): 부가 요소, 자르기 구간, 소리, 화면 비율, 느린 구간
mixin EditorShotSettingActions on Notifier<EditorState> {
  void recordUndoPoint();

  // 영상 길이 (0: 아직 모름 > 자동 구간을 건드리지 않음)
  Duration _videoDuration = Duration.zero;
  // 타구 목록이 잠시 비는 변경 중
  bool _isTrimResolvePaused = false;

  /// 영상 길이를 앎 > 어긋난 채 저장된 자동 구간 바로잡기 (저장 기준도 함께, 안 저장한 변경으로 치지 않음)
  void attachVideoDuration(Duration videoDuration) {
    _videoDuration = videoDuration;
    final ShotContent opened = state.currentContent.withResolvedTrim(
      videoDuration,
    );
    state = state.copyWith(
      savedContent: state.savedContent.withResolvedTrim(videoDuration),
      trim: () => opened.trim,
      isTrimAuto: opened.isTrimAuto,
    );
  }

  /// 저장 기준의 자동 구간을 그 타구에 맞춤 (타구가 없는 기준은 그대로)
  ShotContent resolveSavedTrim(ShotContent saved) =>
      saved.flights.isEmpty ? saved : saved.withResolvedTrim(_videoDuration);

  /// 편집 화면 안에서 분석 결과를 처음 적용한 뒤 자동 구간 적용 (설정이 켜졌을 때, 되돌리기 기록·변경 표시 없음)
  Future<void> applyAutoTrimToAnalysisResult() async {
    final bool isEnabled = await ref.read(autoTrimSettingProvider.future);
    if (!isEnabled || !ref.mounted || _videoDuration <= Duration.zero) return;
    final ShotContent trimmed = state.currentContent.withAutoTrim(
      _videoDuration,
    );
    if (trimmed.trim == null || state.trim != null) return;
    state = state.copyWith(
      savedContent: state.savedContent.withAutoTrim(_videoDuration),
      trim: () => trimmed.trim,
      isTrimAuto: true,
    );
  }

  /// 타구나 선택이 바뀐 때만 자동 구간 다시 계산 (재생·탭 변경은 지금 구간 유지)
  void followFlightChange(EditorState? previous, EditorState next) {
    if (previous != null &&
        previous.selectedFlightIndex == next.selectedFlightIndex &&
        listEquals(previous.flights, next.flights)) {
      return;
    }
    resolveAutoTrim();
  }

  /// 자동 구간을 지금 타구·선택에서 다시 계산 (되돌리기 기록 없음)
  /// 만들 구간이 없으면 자동인 채 전체, 타구가 없으면 자동 끔
  void resolveAutoTrim() {
    if (_isTrimResolvePaused ||
        !state.isTrimAuto ||
        _videoDuration <= Duration.zero) {
      return;
    }
    setTrim(
      ShotTrimRange.resolvedAutoFor(
        state.trim,
        state.flights,
        videoDuration: _videoDuration,
        selectedFlightIndex: state.selectedFlightIndex,
      ),
      shouldRecordUndo: false,
      isAuto: ShotTrimRange.flightSpansOf(state.flights).isNotEmpty,
    );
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

  /// 원본 소리 켜기 <-> 끄기 (되돌리기 1회)
  void toggleSound() {
    recordUndoPoint();
    state = state.copyWith(
      clipEdit: state.clipEdit.copyWith(
        isSoundMuted: !state.clipEdit.isSoundMuted,
      ),
    );
  }

  /// 치는 순간 느리게 단계 변경 (되돌리기 1회)
  void setSlowMotion(ShotSlowMotion slowMotion) {
    if (slowMotion == state.clipEdit.slowMotion) return;
    recordUndoPoint();
    state = state.copyWith(
      clipEdit: state.clipEdit.copyWith(slowMotion: slowMotion),
    );
  }

  /// 저장 화면 비율 변경 (되돌리기 1회, 자리는 자동부터)
  void setAspectRatio(ShotAspectRatio ratio) {
    if (ratio == state.clipEdit.aspectRatio) return;
    recordUndoPoint();
    state = state.copyWith(clipEdit: state.clipEdit.withAspectRatio(ratio));
  }

  /// 화면 영역 끌어 옮기기 (delta: 보이는 방향 0..1 이동량, 끌기 시작에 recordUndoPoint 1회)
  void dragFrame(Offset delta, {required double videoAspectRatio}) {
    final Offset center = state.frameFor(videoAspectRatio).area.center + delta;
    state = state.copyWith(
      // 저장 좌표는 좌우 반전 전 기준
      clipEdit: state.clipEdit.withFrameCenter(
        state.isMirrored ? Offset(1 - center.dx, center.dy) : center,
      ),
    );
  }

  /// 자르기 구간 변경 (null: 전체, 되돌리기 1회, 바뀐 게 없으면 기록 안 함)
  /// shouldRecordUndo: 끌기 중 갱신이면 false (시작에 recordUndoPoint 1회)
  /// isAuto: 고른 타구에서 자동으로 정함 (직접 고른 구간은 false, 자동인데 null이면 만들 구간이 없어 전체)
  void setTrim(
    ShotTrimRange? nextTrim, {
    bool shouldRecordUndo = true,
    bool isAuto = false,
  }) {
    if (nextTrim == state.trim && isAuto == state.isTrimAuto) return;
    if (shouldRecordUndo) recordUndoPoint();
    state = state.copyWith(trim: () => nextTrim, isTrimAuto: isAuto);
  }
}
