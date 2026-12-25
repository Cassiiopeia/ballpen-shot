import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/core/lifecycle/app_foreground_state.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_time_shift.dart';
import 'package:ballpen_shot/features/auto_track/data/ranged_swing_source.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_run_input.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_progress_meter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/core/failure/analysis_failure_callback.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 앱 수준 분석 대기열 (화면을 나갔다 들어와도 유지하려 autoDispose 아님)
final analysisQueueProvider =
    NotifierProvider<AnalysisQueueNotifier, List<AnalysisJob>>(
      AnalysisQueueNotifier.new,
    );

/// 분석 대기열: 영상을 순서대로 하나씩 자동 분석, 취소·지우기, 멈춤·재개(앱 밖 #152), 끝난 결과 보관
/// 동시 분석은 폰 부담이 커서 하나가 끝나야(실패·취소 포함) 다음을 시작
class AnalysisQueueNotifier extends Notifier<List<AnalysisJob>> {
  // 로그 접두사
  static const String _logTag = 'analysis queue';
  // 취소·멈춘 분석이 정리되기를 기다리는 상한 (평소는 추론 1회 안에 끝남)
  static const Duration _cancelledRunGrace = Duration(seconds: 15);

  int _nextJobId = 0;
  int _batchNumber = 0;
  bool _isRunningJob = false;
  // 새 분석 시작을 미루는 작업 수 (영상 가져오기와 디코더를 다투지 않게)
  int _startHoldCount = 0;
  bool _isDisposed = false;
  bool _isPaused = false;
  // 지금 도는 분석 중에 앱이 뒤로 간 적이 있는지
  bool _didLeaveAppDuringRun = false;
  AutoTrackRun? _currentRun;
  int? _heldJobId; // 메모리에 둔 채 세운 작업
  late bool Function() _isRunInputUnchanged; // 지금 실행의 영상·방식 설정이 그대로인지

  @override
  List<AnalysisJob> build() {
    ref.onDispose(() {
      _isDisposed = true;
      _currentRun?.cancel();
    });
    return const <AnalysisJob>[];
  }

  /// 영상들을 고른 순서대로 대기열 끝에 추가하고 분석 시작 (지원하지 않는 환경이면 무시)
  void enqueue(List<String> videoPaths) {
    if (!ref.read(isAutoTrackSupportedProvider) || videoPaths.isEmpty) return;
    final int batchNumber = _resolveBatchNumber();
    state = <AnalysisJob>[
      ...state,
      for (final String videoPath in videoPaths)
        AnalysisJob(
          id: _nextJobId++,
          videoPath: videoPath,
          batchNumber: batchNumber,
        ),
    ];
    AppLogger.info(
      _logTag,
      'enqueued : count=${videoPaths.length} total=${state.length}',
    );
    unawaited(_startNextJob());
  }

  /// 자동 분석을 쓸 수 있는 환경인지
  bool get isAnalysisSupported => ref.read(isAutoTrackSupportedProvider);

  /// 샷의 영상 하나 추가 (그 샷의 이전 작업은 뺌), shouldRunNext면 대기 줄 맨 앞
  void enqueueForShot({
    required String shotId,
    required String videoPath,
    bool shouldRunNext = false,
    bool isLowMemoryRetry = false,
    AnalysisRange? analysisRange,
  }) {
    if (!isAnalysisSupported) return;
    // 번호 먼저 (이전 작업을 뺀 뒤 정하면 다시 시도가 새 묶음이 됨)
    final int batchNumber = _resolveBatchNumber();
    removeShotJobs(<String>{shotId});
    final AnalysisJob job = AnalysisJob(
      id: _nextJobId++,
      videoPath: videoPath,
      shotId: shotId,
      batchNumber: batchNumber,
      isLowMemoryRetry: isLowMemoryRetry,
      analysisRange: analysisRange,
    );
    final int firstWaitingPosition = state.indexWhere(
      (AnalysisJob queuedJob) => queuedJob.status == AnalysisJobStatus.waiting,
    );
    final int insertPosition = shouldRunNext && firstWaitingPosition >= 0
        ? firstWaitingPosition
        : state.length;
    state = <AnalysisJob>[
      ...state.sublist(0, insertPosition),
      job,
      ...state.sublist(insertPosition),
    ];
    AppLogger.info(
      _logTag,
      'enqueued for shot : job=${job.id} total=${state.length}',
    );
    unawaited(_startNextJob());
  }

  /// 샷들의 작업 빼기 (분석 중이면 취소하고 다음 영상으로 넘어감)
  void removeShotJobs(Set<String> shotIds) {
    for (final AnalysisJob job in List<AnalysisJob>.of(state)) {
      if (!shotIds.contains(job.shotId)) continue;
      if (job.isActive) {
        cancel(job.id);
      } else {
        _removeJob(job.id);
      }
    }
  }

  /// 분석 중이면 취소, 대기 중이면 빼기 (취소하면 다음 영상으로 넘어감)
  void cancel(int jobId) {
    final AnalysisJob? job = _findJob(jobId);
    if (job == null || !job.isActive) return;
    AppLogger.info(_logTag, 'cancelled : job=$jobId status=${job.status.name}');
    final bool isRunning = job.status == AnalysisJobStatus.analyzing;
    if (isRunning || jobId == _heldJobId) _currentRun?.cancel();
    _removeJob(jobId);
  }

  /// 앱 밖에서 이어 갈 수 없어 멈췄는지 (다음 영상을 시작하지 않음)
  bool get isPaused => _isPaused;

  /// 멈춤: 분석 중인 영상은 메모리에 둔 채 세우고 상태만 대기 (다시 시작하면 그 자리부터, 앱이 꺼지면 처음부터)
  /// 끝난 영상의 결과는 이미 샷에 저장돼 다시 분석하지 않음
  void pause() {
    if (_isPaused) return;
    _isPaused = true;
    final AnalysisJob? analyzingJob = state
        .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
        .firstOrNull;
    AppLogger.info(_logTag, 'paused : job=${analyzingJob?.id}');
    if (analyzingJob == null) return;
    _heldJobId = analyzingJob.id;
    _currentRun?.holdGate.hold();
    _updateJob(
      analyzingJob.id,
      (AnalysisJob current) => current.copyWith(
        status: AnalysisJobStatus.waiting,
        isResumedAfterPause: true,
      ),
    );
  }

  /// 앱이 뒤로 감: 지금 도는 분석이 실패하면 실패로 남기지 않고 다시 분석 (#556)
  void noteAppLeftForeground() => _didLeaveAppDuringRun = true;

  /// 멈춤 풀기: 세운 영상이 있으면 그 자리부터, 없으면 대기 중 첫 영상부터
  void resume() {
    if (!_isPaused) return;
    _isPaused = false;
    AppLogger.info(_logTag, 'resumed : heldJob=$_heldJobId');
    _releaseHeldJob();
    unawaited(_startNextJob());
  }

  /// 세운 작업 > 입력이 같으면 분석 중으로 되돌리고 읽기 재개, 다르면 버리고 처음부터
  void _releaseHeldJob() {
    final int? heldJobId = _heldJobId;
    if (heldJobId == null) return;
    _heldJobId = null;
    if (!_isRunInputUnchanged()) {
      AppLogger.info(_logTag, 'held input changed > restart : job=$heldJobId');
      _currentRun?.cancel();
      _returnToWaiting(heldJobId);
      return;
    }
    _updateJob(
      heldJobId,
      (AnalysisJob current) =>
          current.copyWith(status: AnalysisJobStatus.analyzing),
    );
    _currentRun?.holdGate.release();
  }

  /// 끝난·실패한 영상 지우기
  void dismiss(int jobId) {
    final AnalysisJob? job = _findJob(jobId);
    if (job == null || job.isActive) return;
    _removeJob(jobId);
  }

  /// 샷 없이 실패한 영상 다시 분석: 그 작업을 빼고 대기 줄 끝에 다시 넣음
  void retry(int jobId) {
    final AnalysisJob? job = _findJob(jobId);
    if (job == null || job.status != AnalysisJobStatus.failed) return;
    _removeJob(jobId);
    enqueue(<String>[job.videoPath]);
  }

  /// 끝난 묶음 치우기: 샷 없는 끝난·실패 영상과 실패한 샷 작업을 뺌 (끝난 샷 작업은 편집기 결과용으로 남김)
  void dismissEndedJobs() {
    state = <AnalysisJob>[
      for (final AnalysisJob job in state)
        if (job.isActive ||
            (job.shotId != null && job.status == AnalysisJobStatus.finished))
          job,
    ];
  }

  /// 끝난·실패한 영상 모두 지우기 (샷에 묶인 작업은 그대로)
  void dismissAllFinished() {
    state = <AnalysisJob>[
      for (final AnalysisJob job in state)
        if (job.isActive || job.shotId != null) job,
    ];
  }

  /// 지금 묶음이 끝나 분석 카드가 내려갔으면 새 묶음 시작, 아니면(진행 중·실패 남음) 지금 묶음에 이어 붙임
  int _resolveBatchNumber() {
    if (!AnalysisQueueSummary.fromJobs(state).isVisible) _batchNumber++;
    return _batchNumber;
  }

  AnalysisJob? _findJob(int jobId) {
    for (final AnalysisJob job in state) {
      if (job.id == jobId) return job;
    }
    return null;
  }

  void _removeJob(int jobId) {
    state = <AnalysisJob>[
      for (final AnalysisJob job in state)
        if (job.id != jobId) job,
    ];
  }

  /// 이미 빠진 건(취소)은 건너뜀
  void _updateJob(int jobId, AnalysisJob Function(AnalysisJob job) update) {
    state = <AnalysisJob>[
      for (final AnalysisJob job in state) job.id == jobId ? update(job) : job,
    ];
  }

  /// 영상 하나의 분석 실행: 진행률(앞으로만)·초안 타구를 그 영상 상태에 반영 (현재 실행일 때만)
  AutoTrackRun _createRunFor(
    AnalysisJob job, {
    required Duration Function() readStartOffset,
  }) {
    late final AutoTrackRun run;
    run = AutoTrackRun(
      isLowMemoryRetry: job.isLowMemoryRetry,
      onDraftShot: (AutoTrackCandidate draftShot) {
        if (identical(_currentRun, run)) {
          _updateJob(
            job.id,
            (AnalysisJob current) => current.copyWith(
              draftShots: <AutoTrackCandidate>[
                ...current.draftShots,
                readStartOffset() == Duration.zero
                    ? draftShot
                    : shiftAutoTrackCandidate(draftShot, readStartOffset()),
              ],
            ),
          );
        }
      },
      onProgressEstimate: (AutoTrackProgressEstimate estimate) {
        if (identical(_currentRun, run)) {
          _updateJob(
            job.id,
            (AnalysisJob current) => current.copyWith(
              progress: current.progress.advancedTo(
                estimate.stage,
                estimate.fraction,
                estimatedRemaining: estimate.remaining,
              ),
            ),
          );
        }
      },
    );
    return run;
  }

  void _markJobFinished(
    AnalysisJob job,
    AutoTrackResult autoTrackResult,
    AnalysisMethodSettings methodSettings,
  ) {
    AppLogger.info(
      _logTag,
      'job finished : job=${job.id}'
      ' confirmed=${autoTrackResult.confirmedShots.length}'
      ' possible=${autoTrackResult.possibleShots.length}',
    );
    _updateJob(
      job.id,
      (AnalysisJob current) => current.copyWith(
        status: AnalysisJobStatus.finished,
        progress: current.progress.advancedTo(
          AutoTrackStage.buildingTrajectory,
          1,
        ),
        autoTrackResult: autoTrackResult,
        methodSettings: methodSettings,
      ),
    );
  }

  /// 실패 사유를 분류해 로그와 영상 상태에 함께 남김 > 실패 알림 (테스트 빌드 자동 전송)
  void _markJobFailed(AnalysisJob job, Object error) {
    final FailureReason reason = AutoTrackFailureClassifier.classify(error);
    AppLogger.error(
      _logTag,
      'job failed : job=${job.id} reason=${reason.name}',
      error: error,
    );
    _updateJob(
      job.id,
      (AnalysisJob current) => current.copyWith(
        status: AnalysisJobStatus.failed,
        failureReason: reason,
      ),
    );
    ref
        .read(analysisFailureCallbackProvider)
        ?.call(
          videoPath: job.videoPath,
          trigger: 'queueJobFailed',
          failureReasonName: reason.name,
          error: error,
          queueJobs: <Map<String, Object?>>[
            for (final AnalysisJob queuedJob in state)
              queuedJob.toDiagnosticJson(),
          ],
        );
  }

  /// 앱 밖 실패: 실패로 남기지 않고 대기 줄 맨 앞으로 되돌려 멈춤 (앞 화면 복귀 시 재개, #247)
  /// iOS 백그라운드는 영상 디코드가 중단될 수 있음(Operation Interrupted): 실패로 남기면 남은 영상까지 연달아 실패
  void _pauseAfterBackgroundFailure(AnalysisJob job, Object error) {
    AppLogger.warning(
      _logTag,
      'job failed outside app > paused : job=${job.id}'
      ' reason=${AutoTrackFailureClassifier.classify(error).name}',
      error: error,
    );
    _isPaused = true;
    _returnToWaiting(job.id);
  }

  /// 앱을 나갔다 온 분석의 실패: 복귀한 뒤에 오류가 도착해도 대기 줄로 되돌려 처음부터 다시 (#556)
  /// 다시 하는 분석은 앱 안에서만 돌면 실패가 그대로 남음 (되풀이 없음)
  void _requeueAfterAppReturn(AnalysisJob job, Object error) {
    AppLogger.warning(
      _logTag,
      'job failed after leaving app > requeued : job=${job.id}'
      ' reason=${AutoTrackFailureClassifier.classify(error).name}',
      error: error,
    );
    _returnToWaiting(job.id);
  }

  /// 분석 중이던 영상 > 대기 (진행률·초안 타구 비움)
  void _returnToWaiting(int jobId) {
    _updateJob(
      jobId,
      (AnalysisJob current) => current.copyWith(
        status: AnalysisJobStatus.waiting,
        progress: AnalysisProgress.notStarted,
        draftShots: const <AutoTrackCandidate>[],
        isResumedAfterPause: true,
      ),
    );
  }

  /// 새 분석 시작을 미루는 작업(영상 가져오기)이 진행 중
  bool get isStartHeld => _startHoldCount > 0;

  /// 대기 중 첫 영상 분석: 소스 준비 > 분석 > 끝남(기기 속도 기록)·실패 반영(앱 밖 실패는 멈춤, 나갔다 온 실패는 다시) > 다음 영상 (성공·실패·취소 공통, 멈춤이면 시작 안 함)
  /// 작업이 끝날 때까지 새 분석 시작을 미룸 (진행 중 분석은 그대로, 성공·실패 공통으로 다시 시작)
  Future<T> holdStartWhile<T>(Future<T> Function() task) async {
    _startHoldCount++;
    try {
      return await task();
    } finally {
      _startHoldCount--;
      unawaited(_startNextJob());
    }
  }

  Future<void> _startNextJob() async {
    if (_isRunningJob || _isDisposed || _isPaused || _startHoldCount > 0) {
      return;
    }
    final int waitingPosition = state.indexWhere(
      (AnalysisJob job) => job.status == AnalysisJobStatus.waiting,
    );
    if (waitingPosition < 0) return;
    final AnalysisJob job = state[waitingPosition];
    _isRunningJob = true;
    _didLeaveAppDuringRun = !ref.read(isAppInForegroundProvider)();
    // 구간 분석이면 구간만 있는 영상처럼 읽고, 결과 시각은 원본 기준으로 되돌림
    RangedSwingSource? rangedSource;
    Duration readStartOffset() => rangedSource?.startOffset ?? Duration.zero;
    final AutoTrackRun run = _createRunFor(
      job,
      readStartOffset: readStartOffset,
    );
    _currentRun = run;
    AppLogger.info(
      _logTag,
      'job started : job=${job.id} ${LogValueSanitizer.describeVideoFile(job.videoPath)}',
    );
    _updateJob(
      job.id,
      (AnalysisJob current) => current.copyWith(
        status: AnalysisJobStatus.analyzing,
        progress: AnalysisProgress.startedNow(),
      ),
    );
    try {
      final SwingSources sources = ref.read(swingSourcesFactoryProvider)(
        job.videoPath,
      );
      rangedSource = RangedSwingSource.wrapOrNull(
        sources.frameSource,
        job.analysisRange,
      );
      final AutoTrackService service = ref.read(autoTrackServiceProvider);
      _isRunInputUnchanged = watchAnalysisRunInput(
        videoPath: job.videoPath,
        readService: () => ref.read(autoTrackServiceProvider),
      );
      final AutoTrackResult autoTrackResult = await run.abandonAfterCancel(
        service.analyze(
          frameSource: rangedSource ?? sources.frameSource,
          audioSource: rangedSource ?? sources.audioSource,
          run: run,
          videoFileName: LogValueSanitizer.fileNameOf(job.videoPath),
        ),
        _cancelledRunGrace,
      );
      if (!run.isCancelled) {
        _markJobFinished(
          job,
          // 전체 분석은 결과를 그대로 (구간 분석만 시각 되돌림)
          rangedSource == null
              ? autoTrackResult
              : shiftAutoTrackResult(autoTrackResult, readStartOffset()),
          service.effectiveMethodSettings,
        );
        // 세운 적 있으면 걸린 시간에 대기가 섞여 기기 속도에 넣지 않음
        if (!run.holdGate.hasBeenHeld) {
          unawaited(
            ref
                .read(analysisSpeedRecordProvider.notifier)
                .recordFinishedAnalysis(service, autoTrackResult),
          );
        }
      }
    } on AutoTrackCancelledException {
      // 취소는 이미 목록에서 빠짐
    } catch (error) {
      if (run.isCancelled) {
        // 취소·멈춤으로 끝난 실행은 결과를 남기지 않음
      } else if (error is AutoTrackOutOfMemoryException) {
        // 메모리 부족 멈춤은 백그라운드여도 실패로 남김 (스스로 다시 시작하면 되풀이)
        _markJobFailed(job, error);
      } else if (!ref.read(isAppInForegroundProvider)()) {
        _pauseAfterBackgroundFailure(job, error);
      } else if (_didLeaveAppDuringRun) {
        _requeueAfterAppReturn(job, error);
      } else {
        _markJobFailed(job, error);
      }
    } finally {
      _currentRun = null;
      _heldJobId = null;
      _isRunningJob = false;
      unawaited(_startNextJob());
    }
  }
}
