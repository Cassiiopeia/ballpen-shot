import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 줄: 영상 고르기 위에 떠 있는 한 줄 "분석 중 2/5 · 공 찾는 중 · 57%" + 얇은 진행 막대, 누르면 목록 시트
/// 볼 것이 없으면(AnalysisQueueSummary.isVisible) 높이 0, 보일 때는 아래에 쌓기 간격 포함
class AnalysisQueueBar extends ConsumerWidget {
  const AnalysisQueueBar({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    return AnimatedSize(
      duration: BsMotion.resolve(context, BsMotion.normal),
      curve: BsMotion.curve,
      alignment: Alignment.bottomCenter,
      child: summary.isVisible
          ? Padding(
              padding: const EdgeInsets.only(
                bottom: BsSpacing.floatingStackGap,
              ),
              child: _buildBar(summary),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _buildBar(AnalysisQueueSummary summary) {
    final String title = AnalysisStatusLabels.formatBarTitle(summary);
    final String detail = AnalysisStatusLabels.formatBarDetail(summary);
    final AnalysisJob? analyzingJob = summary.analyzingJob;
    return BsPressable(
      semanticLabel: '$title $detail',
      onPressed: () {
        BsHaptics.light();
        onPressed();
      },
      child: BsPanel(
        style: BsSurfaceStyle.floatingBar,
        radius: BsRadius.floating,
        child: SizedBox(
          width: double.infinity,
          height: BsSizes.floatingStatusBarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xl),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      _buildTexts(title, detail),
                      const SizedBox(height: BsSpacing.xs),
                      // 진행 중: 분석 중인 영상 진행률, 끝남: 가득(실패가 있으면 위험 색)
                      BsLinearProgress(
                        progress: summary.hasActiveJob
                            ? analyzingJob?.progress
                            : 1,
                        isDanger:
                            !summary.hasActiveJob && summary.failedCount > 0,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: BsSpacing.md),
                const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: BsSizes.icon,
                  color: BsColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTexts(String title, String detail) {
    return Row(
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          style: BsTypography.label.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BsTypography.label.copyWith(
              color: BsColors.textSecondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
