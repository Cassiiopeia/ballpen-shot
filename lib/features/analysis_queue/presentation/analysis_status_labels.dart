import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 목록 문구: 작업 상태 한 줄, 결과, 분석 카드 제목·한 줄, 끝난 수, 잠시 멈춤 안내 (단계·실패 문구는 AutoTrackStatusLabels)
abstract final class AnalysisStatusLabels {
  // 단계와 남은 시간 사이 구분 (단계 · 진행률과 같은 글자)
  static const String barSegmentSeparator = ' · ';

  // 끝났는데 공을 못 찾음: 다음 행동 한 줄 (다른 영상 또는 편집 화면의 '치는 순간 지정')
  static String toNothingFoundLine(AppLocalizations texts) =>
      texts.queueNothingFound;

  static String formatWaitingPosition(
    AppLocalizations texts,
    int waitingPosition,
  ) => texts.queueWaitingPosition(waitingPosition);

  /// 끝난 작업 결과 한 줄
  static String formatOutcome(AppLocalizations texts, AnalysisJob job) {
    final int confirmedCount = job.autoTrackResult?.confirmedShots.length ?? 0;
    final int possibleCount = job.autoTrackResult?.possibleShots.length ?? 0;
    return switch (job.outcome) {
      AnalysisJobOutcome.foundShots => texts.analysisStatusShotsFound(
        confirmedCount,
      ),
      AnalysisJobOutcome.foundPossibles => texts.analysisStatusPossibleCount(
        possibleCount,
      ),
      _ => texts.analysisStatusNotFound,
    };
  }

  /// 분석 중 한 줄: "공 찾는 중 · 42% · 약 1분 12초 남음" (측정한 남은 시간이 없거나 0이면 뒤를 생략)
  static String formatAnalyzingWithRemaining(
    AppLocalizations texts,
    AnalysisProgress progress,
  ) {
    final Duration? remaining = progress.estimatedRemaining;
    final String analyzingLine = AutoTrackStatusLabels.formatAnalyzing(
      texts,
      progress,
    );
    if (remaining == null || remaining.inSeconds <= 0) return analyzingLine;
    return '$analyzingLine$barSegmentSeparator'
        '${AutoTrackStatusLabels.formatEstimatedRemaining(texts, remaining)}';
  }

  /// 작업 상태 한 줄 (목록 시트)
  static String formatJobStatus(
    AppLocalizations texts,
    AnalysisJob job,
    int waitingPosition, {
    bool isPaused = false,
  }) => switch (job.status) {
    AnalysisJobStatus.waiting => formatWaitingPosition(texts, waitingPosition),
    AnalysisJobStatus.analyzing =>
      isPaused
          ? AutoTrackStatusLabels.formatPausedProgress(texts, job.progress)
          : formatAnalyzingWithRemaining(texts, job.progress),
    AnalysisJobStatus.finished => formatOutcome(texts, job),
    AnalysisJobStatus.failed => AutoTrackStatusLabels.toFailureLine(
      texts,
      job.failureReason,
    ),
  };

  /// 진행 중 카드 제목: "분석 중 2/5"
  static String formatCardTitle(
    AppLocalizations texts,
    AnalysisQueueSummary summary, {
    bool isPaused = false,
  }) =>
      '${isPaused ? texts.analysisStatusPaused : texts.analysisStatusAnalyzing} '
      '${summary.endedCount + 1}/${summary.totalCount}';

  /// 진행 중 카드 한 줄: 단계 · 진행률 (아직 시작 전이면 대기)
  static String formatCardLine(
    AppLocalizations texts,
    AnalysisQueueSummary summary,
  ) {
    final AnalysisJob? analyzingJob = summary.analyzingJob;
    return analyzingJob == null
        ? AutoTrackStatusLabels.toWaitingTitle(texts)
        : AutoTrackStatusLabels.formatAnalyzing(texts, analyzingJob.progress);
  }

  /// 끝난 묶음 제목: "5개 중 4개 찾음" (한 개면 결과 문장)
  static String formatDoneTitle(
    AppLocalizations texts,
    AnalysisQueueSummary summary,
  ) {
    final int foundCount = summary.batchJobs
        .where(
          (AnalysisJob job) =>
              job.outcome == AnalysisJobOutcome.foundShots ||
              job.outcome == AnalysisJobOutcome.foundPossibles,
        )
        .length;
    if (summary.totalCount == 1) {
      return foundCount == 1
          ? texts.analysisCardBallFound
          : texts.analysisCardBallNotFound;
    }
    return texts.analysisCardFoundCount(summary.totalCount, foundCount);
  }

  /// 목록 시트 머리 오른쪽: "3/5 끝"
  static String formatEndedCount(
    AppLocalizations texts,
    AnalysisQueueSummary summary,
  ) => texts.queueEndedCount(summary.endedCount, summary.totalCount);
}
