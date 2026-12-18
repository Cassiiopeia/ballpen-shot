import 'package:ballpen_shot/core/format/analysis_pause_labels.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';

/// 분석 목록 문구: 작업 상태 한 줄, 결과, 분석 줄 제목·보조 글·구분, 끝난 수, 잠시 멈춤 안내 (단계·실패 문구는 AutoTrackStatusLabels)
abstract final class AnalysisStatusLabels {
  // 분석 줄 제목과 상태 글 사이 구분 (단계 · 진행률과 같은 글자)
  static const String barSegmentSeparator = ' · ';

  // 앱 밖 분석 안내: 이어 가는 방식(continued)일 때만 약속, 아니면 앱을 켜 둬야 함
  static const String continuesInBackgroundLine = '다른 앱을 써도 계속 분석해요';
  static const String needsAppOpenLine = '앱을 켜 두면 끝까지 분석해요';
  // 끝났는데 공을 못 찾음: 다음 행동 한 줄 (다른 영상 또는 편집 화면의 '치는 순간 지정')
  static const String nothingFoundLine =
      '공을 못 찾았어요. 다른 영상으로 하거나 편집에서 치는 순간을 직접 지정해 보세요';

  static String formatWaitingPosition(int waitingPosition) =>
      '대기 · $waitingPosition번째';

  /// 끝난 작업 결과 한 줄
  static String formatOutcome(AnalysisJob job) {
    final int confirmedCount = job.autoTrackResult?.confirmedShots.length ?? 0;
    final int possibleCount = job.autoTrackResult?.possibleShots.length ?? 0;
    return switch (job.outcome) {
      AnalysisJobOutcome.foundShots => '타구 $confirmedCount개 찾음',
      AnalysisJobOutcome.foundPossibles => '후보 $possibleCount개',
      _ => '못 찾음',
    };
  }

  /// 분석 중 한 줄: "공 찾는 중 · 42% · 약 1분 12초 남음" (측정한 남은 시간이 없거나 0이면 뒤를 생략)
  static String formatAnalyzingWithRemaining(AnalysisProgress progress) {
    final Duration? remaining = progress.estimatedRemaining;
    final String analyzingLine = AutoTrackStatusLabels.formatAnalyzing(
      progress,
    );
    if (remaining == null || remaining.inSeconds <= 0) return analyzingLine;
    return '$analyzingLine$barSegmentSeparator'
        '${AutoTrackStatusLabels.formatEstimatedRemaining(remaining)}';
  }

  /// 작업 상태 한 줄 (목록 시트)
  static String formatJobStatus(
    AnalysisJob job,
    int waitingPosition, {
    bool isPaused = false,
  }) => switch (job.status) {
    AnalysisJobStatus.waiting => formatWaitingPosition(waitingPosition),
    AnalysisJobStatus.analyzing =>
      isPaused
          ? AutoTrackStatusLabels.formatPausedProgress(job.progress)
          : formatAnalyzingWithRemaining(job.progress),
    AnalysisJobStatus.finished => formatOutcome(job),
    AnalysisJobStatus.failed => AutoTrackStatusLabels.toFailureLine(
      job.failureReason,
    ),
  };

  /// 분석 줄 제목: 진행 중이면 "분석 중 2/5", 끝났으면 "분석 끝 5개"
  static String formatBarTitle(
    AnalysisQueueSummary summary, {
    bool isPaused = false,
  }) => summary.hasActiveJob
      ? '${isPaused ? AnalysisPauseLabels.title : '분석 중'} ${summary.endedCount + 1}/${summary.totalCount}'
      : '분석 끝 ${summary.totalCount}개';

  /// 분석 줄 보조 글: 진행 중이면 단계 · 진행률, 끝났으면 실패 수 (없으면 빈 글)
  static String formatBarDetail(
    AnalysisQueueSummary summary, {
    bool isPaused = false,
  }) {
    final AnalysisJob? analyzingJob = summary.analyzingJob;
    if (analyzingJob != null) {
      // 멈춤이면 제목이 상태를 말하므로 진행률만
      if (isPaused) {
        return AutoTrackStatusLabels.formatPercent(analyzingJob.progress);
      }
      return AutoTrackStatusLabels.formatAnalyzing(analyzingJob.progress);
    }
    if (summary.hasActiveJob) return AutoTrackStatusLabels.waitingTitle;
    return summary.failedCount > 0 ? '실패 ${summary.failedCount}개' : '';
  }

  /// 목록 시트 머리 오른쪽: "3/5 끝"
  static String formatEndedCount(AnalysisQueueSummary summary) =>
      '${summary.endedCount}/${summary.totalCount} 끝';
}
