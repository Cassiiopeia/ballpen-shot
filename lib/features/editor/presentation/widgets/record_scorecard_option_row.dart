import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_scorecard_editing.dart';
import 'package:ballpen_shot/features/editor/application/editor_sheet_coverage_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/scorecard_input_sheet.dart';
import 'package:ballpen_shot/features/shot_overlay/application/scorecard_profile_memory.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_texts.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 기록 탭 스코어 줄: 스코어 표시 입력 시트 + 보이는 구간(필름 손잡이로 줄인 뒤 전체로 되돌림)
class RecordScorecardOptionRow extends ConsumerStatefulWidget {
  const RecordScorecardOptionRow({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  ConsumerState<RecordScorecardOptionRow> createState() =>
      _RecordScorecardOptionRowState();
}

class _RecordScorecardOptionRowState
    extends ConsumerState<RecordScorecardOptionRow> {
  static const String _inputLabel = '입력';
  static const String _editLabel = '고치기';
  static const String _rangeLabel = '보이는 구간';
  static const String _wholeVideoLabel = '영상 전체';
  static const String _resetRangeLabel = '전체로';

  @override
  Widget build(BuildContext context) {
    final (bool hasContent, bool hasLimitedRange) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.overlay.scorecard.hasContent,
          state.overlay.scorecard.hasLimitedRange,
        ),
      ),
    );
    return EditorOptionPair(
      first: EditorOptionField(
        label: ShotScorecardTexts.title,
        child: BsPillButton(
          label: hasContent ? _editLabel : _inputLabel,
          isCompact: true,
          isDense: true,
          isExpanded: true,
          onPressed: _editScorecard,
        ),
      ),
      second: EditorOptionField(
        label: _rangeLabel,
        child: hasLimitedRange
            ? BsPillButton(
                label: _resetRangeLabel,
                isCompact: true,
                isDense: true,
                isExpanded: true,
                onPressed: _resetRange,
              )
            // 구간 제한 없음: 누를 곳이 없는 현재 상태라 흐린 버튼 대신 글자 (옆 버튼과 같은 누름 영역 높이)
            : SizedBox(
                height: BsSizes.touchTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _wholeVideoLabel,
                    maxLines: 1,
                    style: BsTypography.label.copyWith(
                      color: BsColors.textPrimary,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  void _resetRange() {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    editorNotifier.recordUndoPoint();
    EditorScorecardEditing.apply(
      editorNotifier,
      ref.read(editorProvider).overlay.scorecard.withRange(null, null),
    );
  }

  /// 입력 시트: 칸을 바꾸는 대로 영상에 반영 (되돌리기 1회), 빈 표시는 마지막 이름·골프장을 미리 채움
  Future<void> _editScorecard() async {
    final ScorecardProfileMemory profileMemory = ref.read(
      scorecardProfileMemoryProvider,
    );
    final ({String playerName, String courseName}) profile = await profileMemory
        .read();
    if (!mounted) return;
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final ShotScorecard current = ref.read(editorProvider).overlay.scorecard;
    final ShotScorecard initial = current.hasContent
        ? current
        : current.copyWith(
            playerName: profile.playerName,
            courseName: profile.courseName,
          );
    ShotScorecard latest = initial;
    bool isApplied = false;
    void apply(ShotScorecard scorecard) {
      latest = scorecard;
      if (!isApplied) {
        isApplied = true;
        editorNotifier.recordUndoPoint();
      }
      EditorScorecardEditing.apply(editorNotifier, scorecard);
      _reveal(scorecard);
    }

    _reveal(current);
    // 시트가 떠 있는 동안 화면이 갱신을 이어 받도록 유지
    final ProviderSubscription<double> coverageSubscription = ref.listenManual(
      editorSheetCoverageProvider,
      (_, _) {},
    );
    final EditorSheetCoverageNotifier coverageNotifier = ref.read(
      editorSheetCoverageProvider.notifier,
    );
    final bool? isConfirmed = await ScorecardInputSheet.show(
      context: context,
      initial: initial,
      onChanged: apply,
      onCoveredHeightChanged: coverageNotifier.cover,
    );
    coverageNotifier.clear();
    coverageSubscription.close();
    // 미리 채운 값 그대로 확인
    if (isConfirmed == true && !isApplied && initial != current) {
      apply(initial);
    }
    if (isApplied) {
      await profileMemory.write(
        playerName: latest.playerName,
        courseName: latest.courseName,
      );
    }
  }

  void _reveal(ShotScorecard scorecard) {
    final Duration? revealTime = EditorScorecardEditing.revealTimeFor(
      scorecard,
      widget.playback.position.value,
    );
    if (revealTime != null) widget.playback.seekTo(revealTime);
  }
}
