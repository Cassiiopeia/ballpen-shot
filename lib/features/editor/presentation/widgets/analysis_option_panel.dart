import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_custom_settings_section.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_method_picker.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_impact_pick_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_line.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 탭: 분석 방식(머리 줄 + 세그먼트) > 지난 분석 결과 + 치는 순간 지정(글자) + 자동 분석 버튼 (분석 중에는 숨김)
/// 직접 설정 3항목은 시트에서 고름 (패널은 스크롤 없이 한 화면)
class AnalysisOptionPanel extends ConsumerWidget {
  const AnalysisOptionPanel({super.key, required this.videoDurationSeconds});

  // 지금 영상 길이 (예상 시간 기준)
  final double videoDurationSeconds;

  /// 지난 분석 결과 > 한 줄 ("타구 2개 찾음")
  static String formatLastOutcome(
    AppLocalizations texts,
    LastAnalysisOutcome outcome,
  ) => switch (outcome.kind) {
    LastAnalysisOutcomeKind.notAnalyzed => texts.editorNotAnalyzed,
    LastAnalysisOutcomeKind.shotsFound => texts.analysisStatusShotCount(
      outcome.count,
    ),
    LastAnalysisOutcomeKind.possiblesOnly => texts.analysisStatusPossibleCount(
      outcome.count,
    ),
    LastAnalysisOutcomeKind.notFound => texts.editorBallNotFound,
    LastAnalysisOutcomeKind.failed => texts.editorAnalysisFailed,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 큰 글자에서 버튼 줄이 늘면 패널 안에서 스크롤
    return EditorOptionPanelScroll(
      children: <Widget>[
        AnalysisMethodPicker(
          referenceVideoSeconds: videoDurationSeconds,
          onCustomSettingsPressed: () => _showCustomSettingsSheet(context),
        ),
        _buildFooter(ref),
      ],
    );
  }

  /// 지난 분석 결과 한 줄(분석 대기·진행 중이면 숨김) | 치는 순간 지정 + 자동 분석 버튼(분석할 영상이 있을 때만)
  Widget _buildFooter(WidgetRef ref) {
    final bool canAnalyze = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
    );
    final LastAnalysisOutcome? lastOutcome = ref.watch(
      lastAnalysisOutcomeProvider,
    );
    // 직접 그린 선이 있으면 '못 찾았어요'를 숨김 (선을 모두 지우면 다시 보임)
    final bool hasDrawnLine = ref.watch(
      editorProvider.select(
        (EditorState state) => state.currentContent.hasDrawnLine,
      ),
    );
    final LastAnalysisOutcome? outcome =
        hasDrawnLine && lastOutcome?.kind == LastAnalysisOutcomeKind.notFound
        ? null
        : lastOutcome;
    // 분석 중에는 아래 진행 줄(EditorAnalysisIndicator)이 대신함
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    if (isAnalyzing) return const SizedBox.shrink();
    final String? outcomeMessage = outcome == null
        ? null
        : formatLastOutcome(AppLocalizations.of(ref.context), outcome);
    final List<BsPillButton> buttons = <BsPillButton>[
      if (canAnalyze) ...<BsPillButton>[
        _buildPickImpactButton(ref),
        _buildAnalyzeButton(ref),
      ],
    ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Widget outcomeText = outcomeMessage == null
            ? const SizedBox.shrink()
            : Text(
                KoreanLineBreak.keepWordsWhole(outcomeMessage),
                semanticsLabel: outcomeMessage,
                style: EditorContextHint.style,
              );
        // 버튼 옆 두 줄에 못 들어가면 결과 줄 위 > 버튼 아래 (타구 줄과 같은 규칙)
        final bool isStacked =
            outcomeMessage != null &&
            !EditorContextLine.canFitBeside(
              context,
              message: outcomeMessage,
              maximumWidth: constraints.maxWidth,
              others: buttons,
            );
        // 버튼이 한 줄에 안 들어가면 다음 줄로 (글자 2.0, #916)
        final Widget buttonLine = Wrap(
          alignment: WrapAlignment.end,
          // 줄이 나뉘면 주 버튼(마지막)이 윗줄
          verticalDirection: VerticalDirection.up,
          spacing: BsSpacing.xs,
          runSpacing: BsSpacing.xs,
          children: buttons,
        );
        if (isStacked || outcomeMessage == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isStacked) ...<Widget>[
                outcomeText,
                const SizedBox(height: BsSpacing.xs),
              ],
              buttonLine,
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: outcomeText),
            if (canAnalyze) const SizedBox(width: BsSpacing.sm),
            for (final (int index, BsPillButton button) in buttons.indexed) ...[
              if (index > 0) const SizedBox(width: BsSpacing.xs),
              button,
            ],
          ],
        );
      },
    );
  }

  /// 치는 순간 지정 (#313): 시트를 닫고 필름에서 고름
  BsPillButton _buildPickImpactButton(WidgetRef ref) {
    return BsPillButton(
      label: AppLocalizations.of(ref.context).commonPickImpactMoment,
      isTextOnly: true,
      isCompact: true,
      onPressed: () => startImpactPicking(
        editorNotifier: ref.read(editorProvider.notifier),
        autoTrackNotifier: ref.read(autoTrackProvider.notifier),
        impactPickNotifier: ref.read(impactPickProvider.notifier),
      ),
    );
  }

  /// 샷은 다시 찾기 확인 > 화면 밖 분석 연결이 있으면 대기열에서, 없으면 편집기 안에서 분석
  BsPillButton _buildAnalyzeButton(WidgetRef ref) {
    final EditorAnalysisLink? analysisLink = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisLink,
      ),
    );
    return BsPillButton(
      label: AppLocalizations.of(ref.context).editorAutoAnalyze,
      icon: Icons.auto_fix_high_rounded,
      isPrimary: true,
      isCompact: true,
      onPressed: () => unawaited(_analyzeAfterLimitCheck(ref, analysisLink)),
    );
  }

  Future<void> _analyzeAfterLimitCheck(
    WidgetRef ref,
    EditorAnalysisLink? analysisLink,
  ) async {
    final String? shotId = ref.read(editorSessionProvider).shotId;
    final BuildContext context = ref.context;
    if (shotId != null && !await confirmRefind(context, ref, shotId)) return;
    if (analysisLink != null) {
      analysisLink.restartAnalysis();
    } else {
      await ref.read(autoTrackProvider.notifier).restart();
    }
  }

  /// 직접 설정 시트: 제목 + 3항목 (고르면 바로 저장, 영상과 카드 예상 시간에 바로 반영)
  Future<void> _showCustomSettingsSheet(BuildContext context) {
    return showBsBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => Consumer(
        builder: (BuildContext context, WidgetRef ref, _) {
          final AnalysisMethodSelection selection = ref.watch(
            analysisMethodSelectionProvider,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BsSheetTitle(AppLocalizations.of(context).analysisCustom),
              AnalysisCustomSettingsSection(
                settings: selection.customSettings,
                onChanged: ref
                    .read(analysisMethodSelectionProvider.notifier)
                    .updateCustomSettings,
              ),
            ],
          );
        },
      ),
    );
  }
}
