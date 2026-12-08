import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';

/// 대기열 읽기: 샷의 작업 찾기, 대기·분석 중인 샷별 진행, 그 작업 > 편집기용 분석 한 시점
abstract final class ShotAnalysisJobReader {
  /// 대기·분석 중인 샷 작업 > 샷 id별 진행 (격자 칸 표시, 중복 예약 판단)
  static Map<String, ShotAnalysisProgress> toProgressByShotId(
    List<AnalysisJob> jobs,
  ) => <String, ShotAnalysisProgress>{
    for (final AnalysisJob job in jobs)
      if (job.shotId case final String shotId when job.isActive)
        shotId: job.status == AnalysisJobStatus.analyzing
            ? ShotAnalysisProgress.analyzing(job.progress.fraction)
            : const ShotAnalysisProgress.waiting(),
  };

  static bool _isActiveJob(AnalysisJob job) => job.isActive;

  static AnalysisJob? findShotJob(List<AnalysisJob> jobs, String shotId) =>
      jobs.where((AnalysisJob job) => job.shotId == shotId).firstOrNull;

  /// 대기열 > 그 샷 작업의 한 시점 (작업이 없으면 idle)
  static EditorAnalysisSnapshot toEditorSnapshot(
    List<AnalysisJob> jobs,
    String shotId,
  ) {
    final AnalysisJob? job = findShotJob(jobs, shotId);
    if (job == null) return const EditorAnalysisSnapshot();
    return EditorAnalysisSnapshot(
      phase: switch (job.status) {
        AnalysisJobStatus.waiting => EditorAnalysisPhase.waiting,
        AnalysisJobStatus.analyzing => EditorAnalysisPhase.analyzing,
        AnalysisJobStatus.finished => EditorAnalysisPhase.finished,
        AnalysisJobStatus.failed => EditorAnalysisPhase.failed,
      },
      progress: job.progress,
      // 대기열 순서가 곧 실행 순서
      waitingAheadCount: job.status == AnalysisJobStatus.waiting
          ? jobs
                .take(jobs.indexOf(job))
                .where((AnalysisJob aheadJob) => aheadJob.isActive)
                .length
          : 0,
      remainingJobCount: job.status == AnalysisJobStatus.analyzing
          ? jobs.skip(jobs.indexOf(job) + 1).where(_isActiveJob).length
          : 0,
      draftShots: job.draftShots,
      autoTrackResult: job.autoTrackResult,
      failureReason: job.failureReason,
    );
  }
}
