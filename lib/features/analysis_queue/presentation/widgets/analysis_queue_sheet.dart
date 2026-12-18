import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/analysis_pause_labels.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_job_row.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_progress_scene.dart';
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
    required this.buildCourse,
    required this.readTitle,
    required this.buildLeading,
    required this.onOpenPressed,
    required this.onRetryPressed,
    required this.onCancelPressed,
    required this.readBackgroundLine,
  });

  final Widget Function(Animation<double>) buildCourse;
  final String Function(AnalysisJob job) readTitle;
  final Widget Function(AnalysisJob job) buildLeading;
  final ValueChanged<AnalysisJob> onOpenPressed;
  final ValueChanged<AnalysisJob> onRetryPressed;
  final ValueChanged<AnalysisJob> onCancelPressed;
  // 앱 밖 분석 안내 한 줄 (지금 이어 가기 방식에 맞는 문구, 진행 중에만 보임)
  final String Function() readBackgroundLine;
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

/// 분석 목록: 진행 장면(실패가 있으면 마스코트) > 머리 줄(분석 · 끝난 수, 다 끝나면 모두 지우기) > 안내 한 줄(메모리 대기 중이면 멈춤 안내, 아니면 앱 밖 분석 안내) > 지금 묶음 작업 줄들 (실시간 갱신)
/// 편집 열기는 시트를 닫은 뒤 실행, 볼 것이 없어지면 시트를 닫음
class AnalysisQueueSheet extends ConsumerWidget {
  const AnalysisQueueSheet({super.key, required this.rowSource});

  static const String title = '분석';
  static const String dismissAllLabel = '모두 지우기';
  static const String _sceneSemanticLabel = '공이 날아가며 분석 진행을 보여 주는 장면';

  final AnalysisJobRowSource rowSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    // 분석이 메모리를 기다리는 동안만 (진행 중인 작업이 있을 때)
    final bool isPaused =
        summary.hasActiveJob && ref.watch(isAnalysisPausedForMemoryProvider);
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
        // 실패가 없으면 진행·완료 장면, 실패가 있으면 시무룩한 공 (낮은 화면에서는 그림이 줄어듦)
        if (summary.failedCount == 0)
          _buildProgressScene(summary, isPaused)
        else
          Flexible(
            child: BsIllustration(
              kind: _illustrationOf(summary),
              size: BsSizes.sheetIllustration,
            ),
          ),
        _buildHeader(ref, summary),
        if (isPaused)
          _buildNoteLines(const <String>[
            AutoTrackStatusLabels.pausedForMemoryLine,
            AnalysisPauseLabels.resumeLine,
          ])
        else if (summary.hasActiveJob)
          _buildNoteLine(rowSource.readBackgroundLine())
        else if (summary.failedCount == 0 && !_hasFoundBall(summary))
          _buildNoteLine(AnalysisStatusLabels.nothingFoundLine),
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
                  isPaused: isPaused,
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

  /// 실패가 있는 묶음의 마스코트: 진행 중 = 찾는 공, 끝남 = 시무룩한 공 (실패 없는 묶음은 장면이 그림)
  static BsIllustrationKind _illustrationOf(AnalysisQueueSummary summary) {
    if (summary.hasActiveJob) return BsIllustrationKind.analysisSearching;
    return summary.failedCount > 0
        ? BsIllustrationKind.taskFailed
        : BsIllustrationKind.taskSucceeded;
  }

  /// 끝난 묶음에서 공(타구·후보)을 찾은 영상이 하나라도 있는지
  static bool _hasFoundBall(AnalysisQueueSummary summary) =>
      summary.batchJobs.any(
        (AnalysisJob job) =>
            job.outcome == AnalysisJobOutcome.foundShots ||
            job.outcome == AnalysisJobOutcome.foundPossibles,
      );

  /// 머리 줄 아래 안내 두 줄 이하 (짧은 문장 하나씩)
  Widget _buildNoteLines(List<String> lines) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (int index = 0; index < lines.length; index++)
        _buildNoteLine(lines[index], hasBottomGap: index == lines.length - 1),
    ],
  );

  /// 머리 줄 아래 안내 한 줄: 제목과 같은 왼쪽 선
  Widget _buildNoteLine(String line, {bool hasBottomGap = true}) => Padding(
    padding: hasBottomGap
        ? const EdgeInsets.only(bottom: BsSpacing.sm)
        : EdgeInsets.zero,
    child: Text(
      // 좁은 폭·큰 글자에서 단어 중간에 끊지 않음
      KoreanLineBreak.keepWordsWhole(line),
      style: BsTypography.label.copyWith(color: BsColors.textSecondary),
    ),
  );

  /// 분석 결과와 진행 상태를 홈이 제공한 코스 위에 표시
  Widget _buildProgressScene(AnalysisQueueSummary summary, bool isPaused) =>
      AnalysisProgressScene(
        buildCourse: rowSource.buildCourse,
        progressFraction: summary.overallFraction,
        isDone: !summary.hasActiveJob,
        hasFoundBall: _hasFoundBall(summary),
        semanticLabel: _sceneSemanticLabel,
        isPaused: isPaused,
      );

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
