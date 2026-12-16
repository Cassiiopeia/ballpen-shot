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
  // 분석이 메모리를 기다리며 쉬는 중: 앱은 기다릴 뿐이고 스스로 이어짐 (실패 문구가 아님)
  static const String pausedForMemoryLine = '휴대폰 메모리가 부족해 잠시 멈췄어요';
  static const String pausedResumeLine = '곧 이어서 할게요';
  // 멈춘 영상의 상태 앞 글 (진행률은 그대로 뒤에 붙음)
  static const String pausedStatusLabel = '잠시 멈춤';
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

  /// 멈춘 분석 한 줄: "잠시 멈춤 · 45%" (단계 이름 대신, 진행률은 그대로)
  static String formatPausedProgress(AnalysisProgress progress) =>
      '$pausedStatusLabel$barSegmentSeparator${AutoTrackStatusLabels.formatPercent(progress)}';

  /// 작업 상태 한 줄 (목록 시트)
  static String formatJobStatus(
    AnalysisJob job,
    int waitingPosition, {
    bool isPaused = false,
  }) => switch (job.status) {
    AnalysisJobStatus.waiting => formatWaitingPosition(waitingPosition),
    AnalysisJobStatus.analyzing =>
      isPaused
          ? formatPausedProgress(job.progress)
          : AutoTrackStatusLabels.formatAnalyzing(job.progress),
    AnalysisJobStatus.finished => formatOutcome(job),
    AnalysisJobStatus.failed => AutoTrackStatusLabels.toFailureLine(
      job.failureReason,
    ),
  };

  /// 분석 줄 제목: 진행 중이면 "분석 중 2/5", 끝났으면 "분석 끝 5개"
  static String formatBarTitle(AnalysisQueueSummary summary) =>
      summary.hasActiveJob
      ? '분석 중 ${summary.endedCount + 1}/${summary.totalCount}'
      : '분석 끝 ${summary.totalCount}개';

  /// 분석 줄 보조 글: 진행 중이면 단계 · 진행률, 끝났으면 실패 수 (없으면 빈 글)
  static String formatBarDetail(
    AnalysisQueueSummary summary, {
    bool isPaused = false,
  }) {
    final AnalysisJob? analyzingJob = summary.analyzingJob;
    if (analyzingJob != null) {
      if (isPaused) return formatPausedProgress(analyzingJob.progress);
      return AutoTrackStatusLabels.formatAnalyzing(analyzingJob.progress);
    }
    if (summary.hasActiveJob) return AutoTrackStatusLabels.waitingTitle;
    return summary.failedCount > 0 ? '실패 ${summary.failedCount}개' : '';
  }

  /// 목록 시트 머리 오른쪽: "3/5 끝"
  static String formatEndedCount(AnalysisQueueSummary summary) =>
      '${summary.endedCount}/${summary.totalCount} 끝';
}
