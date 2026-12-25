import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';

/// 분석 카드 요약: 지금 묶음(가장 최근 batchNumber)의 작업, 전체·끝난·실패 수, 분석 중인 작업, 줄 표시 여부
/// 끝난 샷 작업만 남은 묶음은 숨김 (결과는 보관함 칸이 보여 줌)
@immutable
class AnalysisQueueSummary {
  const AnalysisQueueSummary._(this.batchJobs);

  /// 대기열 > 지금 묶음 요약 (작업이 없으면 빈 묶음)
  factory AnalysisQueueSummary.fromJobs(List<AnalysisJob> jobs) {
    if (jobs.isEmpty) return const AnalysisQueueSummary._(<AnalysisJob>[]);
    final int latestBatchNumber = jobs
        .map((AnalysisJob job) => job.batchNumber)
        .reduce((int first, int second) => first > second ? first : second);
    return AnalysisQueueSummary._(<AnalysisJob>[
      for (final AnalysisJob job in jobs)
        if (job.batchNumber == latestBatchNumber) job,
    ]);
  }

  // 대기열 순서 그대로 (실행 순서)
  final List<AnalysisJob> batchJobs;

  int get totalCount => batchJobs.length;

  int get endedCount =>
      batchJobs.where((AnalysisJob job) => !job.isActive).length;

  int get failedCount => batchJobs
      .where((AnalysisJob job) => job.status == AnalysisJobStatus.failed)
      .length;

  bool get hasActiveJob => batchJobs.any((AnalysisJob job) => job.isActive);

  AnalysisJob? get analyzingJob => batchJobs
      .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
      .firstOrNull;

  /// 묶음 전체 진행률 0..1: (끝난 수 + 진행 중·세운 영상 진행률) / 전체 (영상이 바뀌거나 세워도 뒤로 가지 않음)
  double get overallFraction => totalCount == 0
      ? 0
      : (endedCount +
                batchJobs
                    .where((AnalysisJob job) => job.isActive)
                    .fold<double>(
                      0,
                      (double sum, AnalysisJob job) =>
                          sum + job.progress.fraction,
                    )) /
            totalCount;

  /// 분석 카드를 보일지: 진행 중이거나, 끝났어도 볼 것(실패, 샷으로 저장하지 못한 결과)이 남음
  bool get isVisible =>
      hasActiveJob ||
      batchJobs.any(
        (AnalysisJob job) =>
            job.status == AnalysisJobStatus.failed ||
            (job.shotId == null && job.status == AnalysisJobStatus.finished),
      );

  /// 대기 중인 작업의 순번 (1부터, 대기가 아니면 0)
  int waitingPositionOf(AnalysisJob job) {
    if (job.status != AnalysisJobStatus.waiting) return 0;
    int waitingPosition = 0;
    for (final AnalysisJob batchJob in batchJobs) {
      if (batchJob.status == AnalysisJobStatus.waiting) waitingPosition++;
      if (identical(batchJob, job)) return waitingPosition;
    }
    return 0;
  }

  @override
  bool operator ==(Object other) =>
      other is AnalysisQueueSummary && listEquals(other.batchJobs, batchJobs);

  @override
  int get hashCode => Object.hashAll(batchJobs);
}
