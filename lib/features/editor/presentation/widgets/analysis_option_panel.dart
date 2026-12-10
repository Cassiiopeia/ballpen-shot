import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_custom_settings_section.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_method_picker.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_impact_pick_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 탭: 머리 줄(분석 방식 · 지금 영상 기준) > 방식 카드 4개 가로 한 줄 > 지난 분석 결과 + 타격 순간 고르기(글자) + 자동 분석 버튼
/// 직접 설정 3항목은 시트에서 고름 (패널은 스크롤 없이 한 화면), 자동 분석 버튼은 대기·분석 중에는 누를 수 없음
class AnalysisOptionPanel extends ConsumerWidget {
  const AnalysisOptionPanel({super.key, required this.videoDurationSeconds});

  // 지금 영상 길이 (예상 시간 기준)
  final double videoDurationSeconds;

  static const String analyzeLabel = '자동 분석';

  /// 지난 분석 결과 > 한 줄 ("지난 분석 · 타구 2개 찾음")
  static String formatLastOutcome(LastAnalysisOutcome outcome) =>
      switch (outcome.kind) {
        LastAnalysisOutcomeKind.notAnalyzed => '아직 자동 분석하지 않았어요',
        LastAnalysisOutcomeKind.shotsFound => '지난 분석 · 타구 ${outcome.count}개 찾음',
        LastAnalysisOutcomeKind.possiblesOnly => '지난 분석 · 후보 ${outcome.count}개',
        LastAnalysisOutcomeKind.notFound => '지난 분석 · 공을 찾지 못했어요',
        LastAnalysisOutcomeKind.failed => '지난 분석 · 분석하지 못했어요',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeader(),
          const SizedBox(height: BsSpacing.sm),
          AnalysisMethodPicker(
            referenceVideoSeconds: videoDurationSeconds,
            onCustomSettingsPressed: () => _showCustomSettingsSheet(context),
          ),
          const SizedBox(height: BsSpacing.sm),
          _buildFooter(ref),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: <Widget>[
        const Expanded(
          child: Text(
            AnalysisMethodLabels.title,
            style: BsTypography.sectionTitle,
          ),
        ),
        if (videoDurationSeconds > 0)
          Text(
            AnalysisMethodLabels.formatReferenceVideo(videoDurationSeconds),
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
      ],
    );
  }

  /// 지난 분석 결과 한 줄(분석 대기·진행 중이면 숨김) | 타격 순간 고르기 + 자동 분석 버튼(분석할 영상이 있을 때만)
  Widget _buildFooter(WidgetRef ref) {
    final bool canAnalyze = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
    );
    final LastAnalysisOutcome? outcome = ref.watch(lastAnalysisOutcomeProvider);
    return Row(
      children: <Widget>[
        Expanded(
          child: outcome == null
              ? const SizedBox.shrink()
              : Text(
                  formatLastOutcome(outcome),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BsTypography.caption.copyWith(
                    color: BsColors.textSecondary,
                  ),
                ),
        ),
        if (canAnalyze) ...<Widget>[
          const SizedBox(width: BsSpacing.sm),
          _buildPickImpactButton(ref),
          const SizedBox(width: BsSpacing.xs),
          _buildAnalyzeButton(ref),
        ],
      ],
    );
  }

  /// 타격 순간 고르기 (#313): 시트를 닫고 필름에서 고름 (분석 중에는 누를 수 없음)
  Widget _buildPickImpactButton(WidgetRef ref) {
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    return BsPillButton(
      label: BsLabels.pickImpactMoment,
      isTextOnly: true,
      isCompact: true,
      onPressed: isAnalyzing
          ? null
          : () => startImpactPicking(
              editorNotifier: ref.read(editorProvider.notifier),
              autoTrackNotifier: ref.read(autoTrackProvider.notifier),
              impactPickNotifier: ref.read(impactPickProvider.notifier),
            ),
    );
  }

  /// 화면 밖 분석 연결이 있으면 대기열에서, 없으면 편집기 안에서 분석
  Widget _buildAnalyzeButton(WidgetRef ref) {
    final EditorAnalysisLink? analysisLink = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisLink,
      ),
    );
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    return BsPillButton(
      label: analyzeLabel,
      icon: Icons.auto_fix_high_rounded,
      isPrimary: true,
      isCompact: true,
      onPressed: isAnalyzing
          ? null
          : analysisLink?.restartAnalysis ??
                ref.read(autoTrackProvider.notifier).restart,
    );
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
              const BsSheetTitle(AnalysisMethodLabels.customTitle),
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
