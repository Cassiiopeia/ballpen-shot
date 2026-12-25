import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/home/application/daily_analysis_charge.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 대기열 작업 상태 > 샷 분석 기록: 시작, 끝(타구·요약·방식·걸린 시간 + 판단값 파일), 실패(사유 + 판단값 파일)
class ShotAnalysisJobRecorder {
  ShotAnalysisJobRecorder(this._ref);

  final Ref _ref;
  // 앞선 기록이 끝난 뒤 다음 기록 (바로 실패해도 '셈' 뒤에 '돌려줌')
  Future<void> _lastRecord = Future<void>.value();

  DailyAnalysisCharge get _charge => DailyAnalysisCharge(_ref);

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 시작(시도 +1, 새 영상은 하루 분석 수에 더함) / 멈춤(시도 -1) / 끝 / 실패 반영(결과 없으면 하루 수 돌려줌), 끝·실패는 판단값도 저장
  Future<void> recordJobStatus(String shotId, AnalysisJob job) =>
      _chain(() => _record(shotId, job));

  /// 대기열에서 빼며 끊긴 시도 -1 (앞선 '시작' 기록 뒤에)
  Future<void> revertAttempt(String shotId) =>
      _chain(() => _recorder.recordAttemptReverted(shotId));

  Future<void> _chain(Future<void> Function() record) {
    final Future<void> recorded = _lastRecord.then((_) => record());
    // 한 건이 실패해도 다음 기록은 이어짐 (오류는 호출한 쪽으로)
    _lastRecord = recorded.catchError((Object _) {});
    return recorded;
  }

  Future<void> _record(String shotId, AnalysisJob job) async {
    final autoTrackResult = job.autoTrackResult;
    switch (job.status) {
      case AnalysisJobStatus.waiting:
        // 멈춘 시도는 세지 않음: 멈춘 채 앱이 종료돼도 상한에 쌓이지 않음 (#556)
        if (job.isResumedAfterPause) {
          await _recorder.recordAttemptReverted(shotId);
        }
      case AnalysisJobStatus.analyzing:
        await _recorder.recordStarted(shotId);
        await _charge.charge(shotId);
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
        await _charge.settle(
          shotId,
          hasResult:
              autoTrackResult.confirmedShots.isNotEmpty ||
              autoTrackResult.possibleShots.isNotEmpty,
        );
        _noticePendingResult(shotId);
        await _recordJudgement(shotId, job);
      case AnalysisJobStatus.failed:
        await _recorder.recordFailed(
          shotId,
          job.failureReason ?? FailureReason.unknown,
        );
        await _charge.settle(shotId, hasResult: false);
        await _recordJudgement(shotId, job);
    }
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
