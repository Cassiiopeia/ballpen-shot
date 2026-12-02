import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_job_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 현황 패널: 머리 줄(분석 중 n/전체, 끝나면 모두 지우기) + 영상 줄 목록, 보일 영상이 없으면 사라짐
/// 샷으로 저장하지 못한 영상만 표시 (샷이 된 영상은 보관함 격자 칸이 상태를 보여 줌)
/// 보관함·시작 화면 위쪽에 같은 여백으로 놓음
class AnalysisQueuePanel extends ConsumerWidget {
  const AnalysisQueuePanel({super.key, required this.onFinishedJobPressed});

  // 끝난 영상 열기 (결과를 편집기로 넘김)
  final ValueChanged<AnalysisJob> onFinishedJobPressed;

  static const String _dismissAllLabel = '모두 지우기';

  static String formatProgressTitle({
    required int finishedCount,
    required int totalCount,
  }) => '분석 중 ${finishedCount + 1}/$totalCount';

  static String formatFinishedTitle(int totalCount) => '분석 끝 $totalCount개';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AnalysisJob> jobs = <AnalysisJob>[
      for (final AnalysisJob job in ref.watch(analysisQueueProvider))
        if (job.shotId == null) job,
    ];
    return AnimatedSize(
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      alignment: Alignment.topCenter,
      child: jobs.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(
                left: BsSpacing.screenEdge,
                right: BsSpacing.screenEdge,
                top: BsSpacing.sm,
                bottom: BsSpacing.sm,
              ),
              child: _buildPanel(ref, jobs),
            ),
    );
  }

  Widget _buildPanel(WidgetRef ref, List<AnalysisJob> jobs) {
    final AnalysisQueueNotifier notifier = ref.read(
      analysisQueueProvider.notifier,
    );
    final int finishedCount = jobs
        .where((AnalysisJob job) => !job.isActive)
        .length;
    final bool isAllFinished = finishedCount == jobs.length;
    int waitingPosition = 0;
    return BsGlassPanel(
      radius: BsRadius.lg,
      padding: const EdgeInsets.only(
        left: BsSpacing.lg,
        top: BsSpacing.md,
        bottom: BsSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: BsSpacing.lg),
            child: _buildTitleRow(
              title: isAllFinished
                  ? formatFinishedTitle(jobs.length)
                  : formatProgressTitle(
                      finishedCount: finishedCount,
                      totalCount: jobs.length,
                    ),
              onDismissAllPressed: isAllFinished
                  ? notifier.dismissAllFinished
                  : null,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: BsSizes.queueListMaxHeight,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (final AnalysisJob job in jobs)
                  AnalysisJobRow(
                    key: ValueKey<int>(job.id),
                    job: job,
                    waitingPosition: job.status == AnalysisJobStatus.waiting
                        ? ++waitingPosition
                        : 0,
                    onOpenPressed: () => onFinishedJobPressed(job),
                    onClosePressed: () => job.isActive
                        ? notifier.cancel(job.id)
                        : notifier.dismiss(job.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleRow({
    required String title,
    required VoidCallback? onDismissAllPressed,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BsTypography.headline,
          ),
        ),
        if (onDismissAllPressed != null)
          BsPillButton(
            label: _dismissAllLabel,
            isCompact: true,
            onPressed: onDismissAllPressed,
          ),
      ],
    );
  }
}
