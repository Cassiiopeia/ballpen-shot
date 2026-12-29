import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/analysis_resume_hint.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_job_row.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_done_seen_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_shot_preview.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 목록 시트 한 줄의 내용과 동작: 샷을 아는 쪽(홈)이 채움
class AnalysisJobRowSource {
  const AnalysisJobRowSource({
    required this.buildPreview,
    required this.readTitle,
    required this.buildLeading,
    required this.onOpenPressed,
    required this.onRetryPressed,
    required this.onCancelPressed,
    required this.readBackgroundLine,
  });

  // 시트 위 장면: 영상 장면과 찾은 선
  final Widget Function(AnalysisJob job, {required bool isSearching})
  buildPreview;
  final String Function(AnalysisJob job) readTitle;
  final Widget Function(AnalysisJob job) buildLeading;
  final ValueChanged<AnalysisJob> onOpenPressed;
  final ValueChanged<AnalysisJob> onRetryPressed;
  final ValueChanged<AnalysisJob> onCancelPressed;
  // 앱 밖 분석 안내 한 줄 (지금 이어 가기 방식에 맞는 문구, 진행 중에만 보임)
  final String Function() readBackgroundLine;
}

/// 분석 목록 시트 열기: 분석 카드를 눌렀을 때
Future<void> showAnalysisQueueSheet(
  BuildContext context,
  AnalysisJobRowSource rowSource,
) {
  return showBsBottomSheet<void>(
    context: context,
    isFullBleed: true,
    builder: (BuildContext sheetContext) =>
        AnalysisQueueSheet(rowSource: rowSource),
  );
}

/// 분석 중 무대: 영상 장면(빛) > 큰 상태 제목 > 끝난 수(다 끝나면 모두 지우기) > 안내 두 줄 자리 > 작업 줄들 (실시간 갱신)
/// 목록 높이는 이번 묶음 영상 수만큼 미리 잡아 줄이 늘어도 보이는 줄이 안 움직임 (#808)
/// 편집 열기는 시트를 닫은 뒤 실행, 작업이 하나도 없으면 시트를 닫음
class AnalysisQueueSheet extends ConsumerWidget {
  const AnalysisQueueSheet({super.key, required this.rowSource});

  // 목록이 미리 잡는 최대 줄 수 (넘으면 스크롤), 안내 자리 줄 수
  static const int _maximumVisibleRows = 5;
  static const int _noteLineCount = 3;

  final AnalysisJobRowSource rowSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    // 분석이 메모리를 기다리는 동안만 (진행 중인 작업이 있을 때)
    final bool isPaused =
        summary.hasActiveJob && ref.watch(isAnalysisPausedForMemoryProvider);
    ref.listen<bool>(
      analysisQueueProvider.select((List<AnalysisJob> jobs) => jobs.isEmpty),
      (_, bool isEmpty) {
        if (isEmpty) Navigator.of(context).maybePop();
      },
    );
    if (summary.totalCount == 0) return const SizedBox.shrink();
    // 가져오는 중이면 아직 안 들어온 영상 자리까지
    final VideoImportState importState = ref.watch(videoImportProvider);
    final int rowCount = math.min(
      _maximumVisibleRows,
      math.max(
        summary.totalCount,
        importState.isShownInBar ? importState.totalCount : 0,
      ),
    );
    final TextScaler textScaler = MediaQuery.textScalerOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 낮은 화면·큰 글자에서는 장면이 줄어듦
        Flexible(
          child: AnalysisShotPreview(
            summary: summary,
            buildPreview: rowSource.buildPreview,
            isPaused: isPaused,
          ),
        ),
        _buildHeadline(ref, texts, summary, isPaused),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            BsSpacing.sheetEdge,
            BsSpacing.lg,
            BsSpacing.sheetEdge,
            BsSpacing.screenEdge,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // 안내가 더 길면 늘어남
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      textScaler.scale(BsTypography.label.fontSize!) *
                          (BsTypography.label.height ?? 1.4) *
                          _noteLineCount +
                      BsSpacing.sm,
                ),
                child: _buildNotes(texts, summary, isPaused),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: BsSizes.queueListMaxHeight,
                ),
                child: SizedBox(
                  height: textScaler.scale(BsSizes.queueRowHeight) * rowCount,
                  child: ListView(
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
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 머리 줄 아래 안내: 메모리 대기면 멈춤 두 줄, 진행 중이면 앱 밖 분석 안내, 다 못 찾으면 다음 행동
  Widget _buildNotes(
    AppLocalizations texts,
    AnalysisQueueSummary summary,
    bool isPaused,
  ) {
    final List<String> lines = isPaused
        ? <String>[
            AutoTrackStatusLabels.toPausedForMemoryLine(texts),
            AnalysisResumeHint.toLine(texts),
          ]
        : summary.hasActiveJob
        ? <String>[rowSource.readBackgroundLine()]
        : summary.failedCount == 0 && !_hasFoundBall(summary)
        ? <String>[AnalysisStatusLabels.toNothingFoundLine(texts)]
        : const <String>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final String line in lines)
          Text(
            // 좁은 폭·큰 글자에서 단어 중간에 끊지 않음
            KoreanLineBreak.keepWordsWhole(line),
            style: BsTypography.label.copyWith(color: BsColors.textSecondary),
          ),
      ],
    );
  }

  /// 끝난 묶음에서 공(타구·후보)을 찾은 영상이 하나라도 있는지
  static bool _hasFoundBall(AnalysisQueueSummary summary) =>
      summary.batchJobs.any(
        (AnalysisJob job) =>
            job.outcome == AnalysisJobOutcome.foundShots ||
            job.outcome == AnalysisJobOutcome.foundPossibles,
      );

  /// 얇고 큰 상태 제목 > 진행 중이면 끝난 수, 다 끝났으면 모두 지우기
  Widget _buildHeadline(
    WidgetRef ref,
    AppLocalizations texts,
    AnalysisQueueSummary summary,
    bool isPaused,
  ) {
    final String title = !summary.hasActiveJob
        ? texts.queueTitle
        : isPaused
        ? texts.analysisStatusPaused
        : texts.analysisStatusAnalyzing;
    return Column(
      children: <Widget>[
        BsRiseIn(
          key: ValueKey<String>(title),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: BsTypography.stageTitle,
          ),
        ),
        const SizedBox(height: BsSpacing.xs),
        // 글과 버튼이 바뀌어도 높이는 같음
        SizedBox(
          height: BsSizes.rowButtonHeight,
          child: Center(
            child: summary.hasActiveJob
                ? Text(
                    AnalysisStatusLabels.formatEndedCount(texts, summary),
                    style: BsTypography.stageBody.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  )
                : BsPillButton(
                    label: texts.queueDismissAll,
                    isCompact: true,
                    onPressed: () => _dismissAll(ref, summary),
                  ),
          ),
        ),
      ],
    );
  }

  void _dismissAll(WidgetRef ref, AnalysisQueueSummary summary) {
    ref
        .read(seenAnalysisBatchProvider.notifier)
        .markSeen(summary.batchJobs.first.batchNumber);
    ref.read(analysisQueueProvider.notifier).dismissEndedJobs();
    // 샷의 끝난 작업은 남으므로 직접 닫음 (전부 비면 위 listen 이 닫음)
    if (ref.read(analysisQueueProvider).isNotEmpty) {
      Navigator.of(ref.context).pop();
    }
  }
}
