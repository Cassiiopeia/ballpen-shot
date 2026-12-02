import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/auto_track_status_pill.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';

/// 분석 대기열 한 줄: 앞 아이콘(진행 원·대기·결과) > 파일 이름 + 상태 글 > 닫기
/// 끝난 영상은 줄 전체가 편집 열기 버튼 (타구를 찾은 건 아니어도 직접 편집 가능)
class AnalysisJobRow extends StatelessWidget {
  const AnalysisJobRow({
    super.key,
    required this.job,
    required this.waitingPosition,
    required this.onOpenPressed,
    required this.onClosePressed,
  });

  final AnalysisJob job;
  // 대기 중일 때 순번 (1부터)
  final int waitingPosition;
  final VoidCallback onOpenPressed;
  final VoidCallback onClosePressed;

  static const String _cancelWaitingLabel = '대기 취소';
  static const String _dismissLabel = '지우기';

  static String formatWaitingLabel(int waitingPosition) =>
      '대기 $waitingPosition';

  static String _formatOutcomeLabel(AnalysisJob job) {
    final int confirmedCount = job.autoTrackResult?.confirmedShots.length ?? 0;
    final int possibleCount = job.autoTrackResult?.possibleShots.length ?? 0;
    return switch (job.outcome) {
      AnalysisJobOutcome.foundShots => '타구 $confirmedCount개 찾음',
      AnalysisJobOutcome.foundPossibles => '후보 $possibleCount개',
      _ => '못 찾음',
    };
  }

  String get _statusLabel => switch (job.status) {
    AnalysisJobStatus.waiting => formatWaitingLabel(waitingPosition),
    AnalysisJobStatus.analyzing =>
      '${AutoTrackStatusPill.toStageLabel(job.stage)} '
          '${PercentLabelFormatter.format(job.progress)}',
    AnalysisJobStatus.finished => _formatOutcomeLabel(job),
    AnalysisJobStatus.failed => '실패',
  };

  String get _closeSemanticLabel => switch (job.status) {
    AnalysisJobStatus.analyzing => BsLabels.cancelAnalysis,
    AnalysisJobStatus.waiting => _cancelWaitingLabel,
    _ => _dismissLabel,
  };

  @override
  Widget build(BuildContext context) {
    final Widget content = SizedBox(
      height: BsSizes.queueRowHeight,
      child: Row(
        children: <Widget>[
          _buildLeading(),
          const SizedBox(width: BsSpacing.md),
          Expanded(child: _buildTexts()),
        ],
      ),
    );
    return Row(
      children: <Widget>[
        Expanded(
          child: job.status == AnalysisJobStatus.finished
              ? BsPressable(
                  semanticLabel: '${job.fileName} 편집',
                  onPressed: onOpenPressed,
                  child: content,
                )
              : content,
        ),
        BsPressable(
          semanticLabel: _closeSemanticLabel,
          onPressed: onClosePressed,
          child: const SizedBox.square(
            dimension: BsSizes.touchTarget,
            child: Icon(
              Icons.close_rounded,
              size: BsSizes.iconSmall,
              color: BsColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLeading() {
    return SizedBox.square(
      dimension: BsSizes.iconSmall,
      child: switch (job.status) {
        AnalysisJobStatus.analyzing => BsProgressSpinner(
          progress: job.progress,
        ),
        AnalysisJobStatus.waiting => const Icon(
          Icons.schedule_rounded,
          size: BsSizes.iconSmall,
          color: BsColors.textSecondary,
        ),
        AnalysisJobStatus.finished => Icon(
          job.outcome == AnalysisJobOutcome.notFound
              ? Icons.remove_rounded
              : Icons.check_rounded,
          size: BsSizes.iconSmall,
          color: job.outcome == AnalysisJobOutcome.notFound
              ? BsColors.textSecondary
              : BsColors.accent,
        ),
        AnalysisJobStatus.failed => const Icon(
          Icons.error_outline_rounded,
          size: BsSizes.iconSmall,
          color: BsColors.danger,
        ),
      },
    );
  }

  Widget _buildTexts() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          job.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.label,
        ),
        Text(
          _statusLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.caption.copyWith(
            color: job.status == AnalysisJobStatus.failed
                ? BsColors.danger
                : BsColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
