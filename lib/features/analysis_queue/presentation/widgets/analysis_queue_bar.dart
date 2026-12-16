import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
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
    // 분석이 메모리를 기다리는 동안은 단계 대신 "잠시 멈춤"
    final bool isPaused =
        summary.hasActiveJob && ref.watch(isAnalysisPausedForMemoryProvider);
    return BsAnimatedSize(
      alignment: Alignment.bottomCenter,
      child: summary.isVisible
          ? Padding(
              padding: const EdgeInsets.only(
                bottom: BsSpacing.floatingStackGap,
              ),
              child: _buildBar(summary, isPaused: isPaused),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _buildBar(AnalysisQueueSummary summary, {required bool isPaused}) {
    final String title = AnalysisStatusLabels.formatBarTitle(summary);
    final String detail = AnalysisStatusLabels.formatBarDetail(
      summary,
      isPaused: isPaused,
    );
    return BsPressable(
      semanticLabel: '$title $detail',
      onPressed: () {
        BsHaptics.light();
        onPressed();
      },
      child: BsPanel(
        style: BsSurfaceStyle.floatingBar,
        radius: BsRadius.pill,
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
                    // 진행 막대는 문구 줄 전체 폭
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildTexts(title, detail),
                      const SizedBox(height: BsSpacing.sm),
                      // 진행 중: 묶음 전체 진행률(영상이 바뀌어도 앞으로만), 끝남: 가득(실패가 있으면 위험 색)
                      BsLinearProgress(
                        progress: summary.hasActiveJob
                            ? summary.overallFraction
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
        Expanded(
          child: Text(
            // 상태 글이 없으면(끝남, 실패 없음) 구분도 없음
            detail.isEmpty
                ? detail
                : '${AnalysisStatusLabels.barSegmentSeparator}$detail',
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
