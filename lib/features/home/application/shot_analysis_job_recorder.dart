import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 대기열 작업 상태 > 샷 분석 기록: 시작, 끝(타구·요약·방식·걸린 시간 + 판단값 파일), 실패(사유 + 판단값 파일)
class ShotAnalysisJobRecorder {
  const ShotAnalysisJobRecorder(this._ref);

  final Ref _ref;

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 시작(시도 +1, 새 영상은 하루 분석 수에 더함) / 멈춤(시도 -1) / 끝 / 실패 반영, 끝·실패는 판단값도 저장
  Future<void> recordJobStatus(String shotId, AnalysisJob job) async {
    final autoTrackResult = job.autoTrackResult;
    switch (job.status) {
      case AnalysisJobStatus.waiting:
        // 멈춘 시도는 세지 않음: 멈춘 채 앱이 종료돼도 상한에 쌓이지 않음 (#556)
        if (job.isResumedAfterPause) {
          await _recorder.recordAttemptReverted(shotId);
        }
      case AnalysisJobStatus.analyzing:
        await _recorder.recordStarted(shotId);
        await _countNewVideo(shotId);
      case AnalysisJobStatus.finished:
        if (autoTrackResult == null) return;
        await _recorder.recordFinished(
          shotId,
          confirmedFlights: AutoTrackFlightMapper.toFlights(
            autoTrackResult.confirmedShots,
          ),
          possibleShotCount: autoTrackResult.possibleShots.length,
          methodKey: job.methodSettings?.resultKey,
          elapsedMilliseconds: autoTrackResult.stageMilliseconds['total'],
        );
        _noticePendingResult(shotId);
        await _recordJudgement(shotId, job);
      case AnalysisJobStatus.failed:
        await _recorder.recordFailed(
          shotId,
          job.failureReason ?? FailureReason.unknown,
        );
        await _recordJudgement(shotId, job);
    }
  }

  /// 새 영상의 첫 분석 시작 > 하루 분석 수에 한 번 더함 (취소·실패 뒤 같은 샷은 다시 세지 않음)
  Future<void> _countNewVideo(String shotId) async {
    final Shot? shot = _ref.read(shotLibraryProvider).value?.findShot(shotId);
    if (!(shot?.isDailyAnalysisUncounted ?? false)) return;
    // 표시를 먼저 지움: 도중에 꺼져도 두 번 세지 않음
    await _recorder.recordDailyCounted(shotId);
    await _ref.read(dailyAnalysisCountProvider.notifier).add();
  }

  /// 그 작업의 판단값을 샷 폴더 파일로 (판단값이 없으면 건너뜀)
  Future<void> _recordJudgement(String shotId, AnalysisJob job) async {
    final judgement = job.analysisJudgement;
    if (judgement == null) return;
    await _recorder.recordJudgement(shotId, judgement.toJson());
  }

  /// 저장한 선이 있어 결과가 적용 대기로 남은 샷 > 보관함 알림 (칸 강조)
  void _noticePendingResult(String shotId) {
    final Shot? shot = _ref.read(shotLibraryProvider).value?.findShot(shotId);
    if (shot?.analysis?.pendingFlights.isEmpty ?? true) return;
    _ref
        .read(libraryNoticeProvider.notifier)
        .showAnalysisFinishedWithPending(shotId);
  }
}
