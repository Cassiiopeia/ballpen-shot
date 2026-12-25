import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/analysis_resume_hint.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_done_seen_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_job_row.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';
import 'package:ballpen_shot/features/video_import/presentation/video_import_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 카드: 보관함 제목 아래 한 장 (진행 고리 그림, "분석 중 2/5", 한 줄, 누르면 목록)
/// 가져오는 중 > 분석 중 > "5개 중 4개 찾음"(결과를 보면 사라짐, 실패는 다시 시도와 함께 남음)
/// 숫자가 바뀌어도 높이 그대로 (아래 격자가 밀리지 않음), 폭이 모자란 안내·실패 문구만 두 줄
class AnalysisProgressCard extends ConsumerWidget {
  const AnalysisProgressCard({
    super.key,
    required this.buildThumbnail,
    required this.onPressed,
    required this.onRetryPressed,
  });

  // 제목·한 줄의 최대 줄 수 (360dp 큰 글자에서 잘리지 않게)
  static const int _maximumTextLines = 2;

  // 작업 그림 (샷 그림, 없으면 영상 아이콘)
  final Widget Function(AnalysisJob job) buildThumbnail;
  // 목록 시트 열기 (닫힐 때 끝남)
  final Future<void> Function() onPressed;
  final ValueChanged<AnalysisJob> onRetryPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    final VideoImportState importState = ref.watch(videoImportProvider);
    final int? seenBatch = ref.watch(seenAnalysisBatchProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    final Widget? card = importState.isShownInBar
        ? _buildImportCard(context, ref, importState, texts)
        : _isShown(summary, seenBatch)
        ? _buildQueueCard(context, ref, summary, texts)
        : null;
    return BsAnimatedSize(
      alignment: Alignment.topCenter,
      child: card == null
          ? const SizedBox(width: double.infinity)
          // 위 칩 줄과 띄움 (아래는 날짜 줄 높이가 같은 간격을 만듦)
          : Padding(
              padding: const EdgeInsets.only(top: BsSpacing.md),
              child: card,
            ),
    );
  }

  /// 진행 중·실패가 남음, 또는 마지막으로 본 것보다 새 묶음 (옛 묶음은 새 작업이 빠져도 다시 뜨지 않음)
  bool _isShown(AnalysisQueueSummary summary, int? seenBatch) =>
      summary.isVisible ||
      (summary.totalCount > 0 &&
          summary.batchJobs.first.batchNumber > (seenBatch ?? -1));

  Widget _buildImportCard(
    BuildContext context,
    WidgetRef ref,
    VideoImportState importState,
    AppLocalizations texts,
  ) {
    final String title = switch (importState.phase) {
      VideoImportPhase.importing ||
      VideoImportPhase.completed => VideoImportLabels.formatImporting(
        texts,
        importState.importedCount,
        importState.totalCount,
      ),
      VideoImportPhase.cancelled => VideoImportLabels.formatCancelled(
        texts,
        importState.importedCount,
      ),
      _ => VideoImportLabels.toPreparing(texts),
    };
    return _buildCard(
      context: context,
      title: title,
      line: texts.analysisCardImportNote,
      progress: importState.isCountUnknown
          ? null
          : importState.progressFraction,
      hasRing: importState.hasProgressBar,
      thumbnail: const Icon(
        Icons.movie_outlined,
        size: BsSizes.icon,
        color: BsColors.textSecondary,
      ),
      trailing: importState.isRunning
          ? BsPillButton(
              label: texts.commonCancel,
              isCompact: true,
              isDense: true,
              onPressed: () =>
                  ref.read(videoImportProvider.notifier).requestCancel(),
            )
          : null,
    );
  }

  Widget _buildQueueCard(
    BuildContext context,
    WidgetRef ref,
    AnalysisQueueSummary summary,
    AppLocalizations texts,
  ) {
    final bool isDone = !summary.hasActiveJob;
    // 분석이 메모리를 기다리는 동안은 단계 대신 "잠시 멈춤"
    final bool isPaused =
        !isDone && ref.watch(isAnalysisPausedForMemoryProvider);
    final bool hasFailed = isDone && summary.failedCount > 0;
    final List<AnalysisJob> jobs = summary.batchJobs;
    // 분석 중인 영상, 끝났으면 마지막 영상 그림
    final AnalysisJob shownJob = summary.analyzingJob ?? jobs.last;
    final String title = isDone
        ? AnalysisStatusLabels.formatDoneTitle(texts, summary)
        : AnalysisStatusLabels.formatCardTitle(
            texts,
            summary,
            isPaused: isPaused,
          );
    final String line = !isDone
        ? (isPaused
              ? AnalysisResumeHint.toLine(texts)
              : AnalysisStatusLabels.formatCardLine(texts, summary))
        : hasFailed
        ? texts.analysisCardFailedNote(summary.failedCount)
        : texts.analysisCardOpenResultNote;
    return _buildCard(
      context: context,
      title: title,
      line: line,
      progress: isDone ? 1 : summary.overallFraction,
      isDanger: hasFailed,
      thumbnail: buildThumbnail(shownJob),
      trailing: hasFailed
          ? BsPillButton(
              label: texts.commonRetry,
              isCompact: true,
              isDense: true,
              isPrimary: true,
              onPressed: () {
                for (final AnalysisJob job in jobs) {
                  if (job.status == AnalysisJobStatus.failed) {
                    onRetryPressed(job);
                  }
                }
              },
            )
          : null,
      onPressed: () async {
        BsHaptics.light();
        await onPressed();
        // 다 끝난 결과를 보고 닫으면 카드를 내림 (실패는 남김)
        if (!ref.context.mounted) return;
        final AnalysisQueueSummary latest = AnalysisQueueSummary.fromJobs(
          ref.read(analysisQueueProvider),
        );
        if (!latest.hasActiveJob &&
            latest.failedCount == 0 &&
            latest.totalCount > 0) {
          ref
              .read(seenAnalysisBatchProvider.notifier)
              .markSeen(latest.batchJobs.first.batchNumber);
        }
      },
    );
  }

  Widget _buildCard({
    required BuildContext context,
    required String title,
    required String line,
    required double? progress,
    required Widget thumbnail,
    bool isDanger = false,
    // 취소 안내는 고리 없음 (진행 값이 없어 계속 도는 것을 막음)
    bool hasRing = true,
    Widget? trailing,
    VoidCallback? onPressed,
  }) {
    final bool isActionBelow = AnalysisJobRow.isActionBelow(context);
    final Widget summaryRow = Row(
      children: <Widget>[
        SizedBox.square(
          dimension: BsSizes.analysisCardRing,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              ClipOval(
                child: SizedBox.square(
                  dimension: BsSizes.analysisCardRing - BsSpacing.sm,
                  child: thumbnail,
                ),
              ),
              if (hasRing)
                BsProgressSpinner(
                  progress: progress,
                  dimension: BsSizes.analysisCardRing,
                  isDanger: isDanger,
                ),
            ],
          ),
        ),
        const SizedBox(width: BsSpacing.md),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                // 큰 글자에서 두 줄이 될 때 단어 중간에 끊지 않음
                KoreanLineBreak.keepWordsWhole(title),
                maxLines: _maximumTextLines,
                overflow: TextOverflow.ellipsis,
                style: BsTypography.label.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(height: BsSpacing.xxs),
              Text(
                KoreanLineBreak.keepWordsWhole(line),
                maxLines: _maximumTextLines,
                overflow: TextOverflow.ellipsis,
                style: BsTypography.caption.copyWith(
                  color: BsColors.textSecondary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (trailing != null && !isActionBelow) ...<Widget>[
          const SizedBox(width: BsSpacing.sm),
          trailing,
        ],
      ],
    );
    final Widget card = BsPanel(
      padding: const EdgeInsets.all(BsSpacing.md),
      child: trailing != null && isActionBelow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[summaryRow, trailing],
            )
          : summaryRow,
    );
    return onPressed == null
        ? card
        : BsPressable(
            semanticLabel: '$title $line',
            onPressed: onPressed,
            child: card,
          );
  }
}
