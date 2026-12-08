import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_job_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 목록 시트 한 줄의 내용과 동작: 샷을 아는 쪽(홈)이 채움
class AnalysisJobRowSource {
  const AnalysisJobRowSource({
    required this.readTitle,
    required this.buildLeading,
    required this.onOpenPressed,
    required this.onRetryPressed,
    required this.onCancelPressed,
  });

  final String Function(AnalysisJob job) readTitle;
  final Widget Function(AnalysisJob job) buildLeading;
  final ValueChanged<AnalysisJob> onOpenPressed;
  final ValueChanged<AnalysisJob> onRetryPressed;
  final ValueChanged<AnalysisJob> onCancelPressed;
}

/// 분석 목록 시트 열기: 분석 줄을 눌렀을 때
Future<void> showAnalysisQueueSheet(
  BuildContext context,
  AnalysisJobRowSource rowSource,
) {
  return showBsBottomSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) =>
        AnalysisQueueSheet(rowSource: rowSource),
  );
}

/// 분석 목록: 마스코트 > 머리 줄(분석 · 끝난 수, 다 끝나면 모두 지우기) > 지금 묶음 작업 줄들 (실시간 갱신)
/// 편집 열기는 시트를 닫은 뒤 실행, 볼 것이 없어지면 시트를 닫음
class AnalysisQueueSheet extends ConsumerWidget {
  const AnalysisQueueSheet({super.key, required this.rowSource});

  static const String title = '분석';
  static const String dismissAllLabel = '모두 지우기';

  final AnalysisJobRowSource rowSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    ref.listen<bool>(
      analysisQueueProvider.select(
        (List<AnalysisJob> jobs) =>
            AnalysisQueueSummary.fromJobs(jobs).isVisible,
      ),
      (_, bool isVisible) {
        if (!isVisible) Navigator.of(context).maybePop();
      },
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 낮은 화면에서는 그림이 줄어듦
        Flexible(
          child: BsIllustration(
            kind: _illustrationOf(summary),
            size: BsSizes.sheetIllustration,
          ),
        ),
        _buildHeader(ref, summary),
        const SizedBox(height: BsSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxHeight: BsSizes.queueListMaxHeight,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: <Widget>[
              for (final AnalysisJob job in summary.batchJobs)
                AnalysisJobRow(
                  key: ValueKey<int>(job.id),
                  job: job,
                  title: rowSource.readTitle(job),
                  leading: rowSource.buildLeading(job),
                  waitingPosition: summary.waitingPositionOf(job),
                  onOpenPressed: () {
                    Navigator.of(context).pop();
                    rowSource.onOpenPressed(job);
                  },
                  onRetryPressed: () => rowSource.onRetryPressed(job),
                  onCancelPressed: () {
                    BsHaptics.light();
                    rowSource.onCancelPressed(job);
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 진행 중 = 찾는 공, 다 끝남 = 기뻐하는 공, 실패가 있으면 시무룩한 공
  static BsIllustrationKind _illustrationOf(AnalysisQueueSummary summary) {
    if (summary.hasActiveJob) return BsIllustrationKind.analysisSearching;
    return summary.failedCount > 0
        ? BsIllustrationKind.taskFailed
        : BsIllustrationKind.taskSucceeded;
  }

  /// 제목 + 오른쪽: 진행 중이면 끝난 수, 다 끝났으면 모두 지우기
  Widget _buildHeader(WidgetRef ref, AnalysisQueueSummary summary) {
    return BsSheetTitle(
      title,
      trailing: summary.hasActiveJob
          ? Text(
              AnalysisStatusLabels.formatEndedCount(summary),
              style: BsTypography.label.copyWith(
                color: BsColors.textSecondary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            )
          : BsPillButton(
              label: dismissAllLabel,
              isCompact: true,
              onPressed: ref
                  .read(analysisQueueProvider.notifier)
                  .dismissEndedJobs,
            ),
    );
  }
}
