import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/record_option_group_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';

/// 기록 탭 스코어 표시 편집: 입력 반영, 필름 손잡이로 보이는 구간 조절
abstract final class EditorScorecardEditing {
  // 손잡이로 줄일 수 있는 가장 짧은 구간 (페이드 두 번)
  static const Duration minimumRange = Duration(milliseconds: 500);

  /// 필름에 보이는 구간 손잡이를 쓰는 상태인지 (기록 탭 스코어 묶음 열림 + 보여 줄 칸 있음)
  static bool isRangeEditable(EditorState state, RecordOptionGroup group) =>
      state.isOptionSheetOpen &&
      state.selectedTab == EditorTab.record &&
      group == RecordOptionGroup.scorecard &&
      state.overlay.scorecard.hasContent;

  /// 스코어 표시 바꾸기 (입력·끌기 중 갱신, 되돌리기는 시작에 recordUndoPoint 1회)
  static void apply(EditorNotifier editorNotifier, ShotScorecard scorecard) {
    editorNotifier.updateOverlay(
      (ShotOverlay overlay) => overlay.copyWith(scorecard: scorecard),
      shouldRecordUndo: false,
    );
  }

  /// 손잡이를 옮긴 구간: 영상 안으로, 최소 길이 유지, 영상 처음·끝에 닿으면 null
  static ShotScorecard withDraggedRange(
    ShotScorecard scorecard, {
    required Duration from,
    required Duration until,
    required Duration videoDuration,
    required bool isStartDragged,
  }) {
    Duration start = from < Duration.zero ? Duration.zero : from;
    Duration end = until > videoDuration ? videoDuration : until;
    // 끄는 쪽을 반대쪽에서 최소 길이만큼 떨어뜨림
    if (end - start < minimumRange) {
      if (isStartDragged) {
        start = end - minimumRange;
        if (start < Duration.zero) start = Duration.zero;
      } else {
        end = start + minimumRange;
        if (end > videoDuration) end = videoDuration;
      }
    }
    return scorecard.withRange(
      start <= Duration.zero ? null : start,
      end >= videoDuration ? null : end,
    );
  }

  /// 지금 시각에 안 보이면 보이는 시각, 보이거나 칸이 비면 null
  static Duration? revealTimeFor(ShotScorecard scorecard, Duration time) {
    final OverlayFadeWindow? window = ShotScorecardWindow.of(scorecard);
    if (window == null || window.opacityAt(time) >= 1) return null;
    final Duration? start = window.start;
    final Duration? end = window.end;
    if (start != null && time < start + OverlayFadeWindow.fadeDuration) {
      return start + OverlayFadeWindow.fadeDuration;
    }
    return end == null ? null : end - OverlayFadeWindow.fadeDuration;
  }
}
