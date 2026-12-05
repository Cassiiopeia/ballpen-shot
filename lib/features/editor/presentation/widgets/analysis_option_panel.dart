import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_method_picker.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 탭: 머리 줄(분석 방식 · 지금 영상 기준) > 지난 분석 결과 한 줄 > 분석 방식 고르기(패널 안 스크롤) > 아래 고정 자동 분석 버튼
/// 자동 분석 버튼은 분석할 영상이 있을 때만, 대기·분석 중에는 누를 수 없음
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
    final bool canAnalyze = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeader(),
          _buildLastOutcomeLine(ref),
          Expanded(
            child: SingleChildScrollView(
              child: AnalysisMethodPicker(
                referenceVideoSeconds: videoDurationSeconds,
              ),
            ),
          ),
          if (canAnalyze) ...<Widget>[
            const SizedBox(height: BsSpacing.sm),
            _buildAnalyzeButton(ref),
          ],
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

  /// 지난 분석 결과 한 줄 (분석 대기·진행 중이면 숨김)
  Widget _buildLastOutcomeLine(WidgetRef ref) {
    final LastAnalysisOutcome? outcome = ref.watch(lastAnalysisOutcomeProvider);
    if (outcome == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.xs),
      child: Text(
        formatLastOutcome(outcome),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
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
      isExpanded: true,
      onPressed: isAnalyzing
          ? null
          : analysisLink?.restartAnalysis ??
                ref.read(autoTrackProvider.notifier).restart,
    );
  }
}
