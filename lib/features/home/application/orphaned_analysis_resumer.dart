import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/failure/interrupted_previous_run_callback.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:ballpen_shot/features/home/application/daily_analysis_charge.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

/// 직전 실행이 분석 도중 꺼졌을 때 자동 재개까지 기다리는 시간 (켜자마자 무거운 분석을 다시 시작하지 않게, 시험에서 교체)
final interruptedAnalysisResumeDelayProvider = Provider<Duration>(
  (Ref ref) => const Duration(seconds: 20),
);

/// 끝나지 않은 분석 재예약: 대기열에 작업이 없는데 pending 인 샷(앱이 도중에 꺼짐, 대기열 밖에서 만든 샷)을 다시 대기열에 넣거나 실패로 기록
/// 순서(앱 실행당 한 번): 직전 종료가 샷 처리와 무관하면 시도 되돌림 > 분석 중 표식이 남았으면 그 샷의 꺼진 횟수 +1 > 끝났거나 멈춘 샷의 남은 하루 수 정산 > 재개 지연
/// 이후 오래된 샷부터(꺼진 적 있는 샷은 뒤로) 재예약, 시도 상한이면 실패 기록·알림
/// 꺼진 횟수 상한이면 실패가 아니라 멈춤: 자동 시작하지 않고 다음 샷 진행, 사용자가 눌러 이어 함 (#526)
class OrphanedAnalysisResumer {
  OrphanedAnalysisResumer(
    this._ref, {
    required void Function(Shot shot) enqueueShot,
    required bool Function() hasRequestInFlight,
  }) : _enqueueShot = enqueueShot,
       _hasRequestInFlight = hasRequestInFlight;

  // 로그 접두사
  static const String _logTag = 'analysis queue';

  final Ref _ref;
  final void Function(Shot shot) _enqueueShot;
  final bool Function() _hasRequestInFlight;
  // 직전 종료 사유·분석 중 표식을 반영했는지 (앱 실행당 한 번)
  bool _isPreviousExitApplied = false;
  // 재예약 처리 중 (같은 샷을 두 번 처리하지 않게)
  bool _isResuming = false;

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 재예약 실행: 남은 하루 수 정산, 직전 종료 사유·분석 중 표식 반영(분석 도중 꺼졌으면 지연) 뒤 보관함을 다시 읽어 처리 (그 사이 요청이 생기면 미룸)
  Future<void> resume() async {
    if (_isResuming) return;
    _isResuming = true;
    // 표식 기록 시작 (직전 실행 값은 덮어쓰기 전에 읽어 둠)
    final AnalyzingShotMarker marker = _ref.read(analyzingShotMarkerProvider);
    try {
      final PreviousProcessExit previousExit = await _readPreviousExit();
      if (!_ref.mounted || _hasRequestInFlight()) return;
      if (!_isPreviousExitApplied) {
        _isPreviousExitApplied = true;
        await _revertAttemptsForUnrelatedExit(marker, previousExit);
        final bool wasInterrupted = await _recordInterruptedShot(
          marker,
          previousExit,
        );
        await _settleStoppedShots();
        if (wasInterrupted) {
          await _waitBeforeResumingInterruptedAnalysis();
        }
      }
      if (!_ref.mounted || _hasRequestInFlight()) return;
      await _requeueOrFail(previousExit);
    } finally {
      _isResuming = false;
    }
  }

  Future<PreviousProcessExit> _readPreviousExit() async {
    try {
      return await _ref.read(previousProcessExitProvider.future);
    } catch (_) {
      return PreviousProcessExit.unknown;
    }
  }

  /// 끝난 기록만 저장하고 꺼진 샷, 거듭 꺼져 멈춘 샷: 센 날짜가 남아 있으면 결과에 따라 확정하거나 돌려줌
  /// (멈춘 샷은 이어 분석을 시작할 때 다시 셈) 대기열에 작업이 있는 샷은 그 작업이 정산하므로 건너뜀
  Future<void> _settleStoppedShots() async {
    final ShotLibraryState? library = _ref.read(shotLibraryProvider).value;
    if (library == null) return;
    final Set<String> queuedShotIds = <String>{
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        ?job.shotId,
    };
    for (final Shot shot in library.shots) {
      final ShotAnalysis? analysis = shot.analysis;
      if (shot.dailyCountedDay == null ||
          analysis == null ||
          (analysis.status == ShotAnalysisStatus.pending &&
              !analysis.isPausedByInterruptions) ||
          queuedShotIds.contains(shot.id)) {
        continue;
      }
      await DailyAnalysisCharge(_ref).settle(
        shot.id,
        hasResult: analysis.confirmedShotCount + analysis.possibleShotCount > 0,
      );
      if (!_ref.mounted) return;
    }
  }

  /// 샷 처리와 무관한 종료면 그때 분석 중이던 샷의 시도 -1 (그 시작으로 올린 횟수)
  /// 대기 중이던 샷은 그대로: 멈출 때 이미 되돌렸고, 앞서 꺼진 횟수는 남김 (#556)
  Future<void> _revertAttemptsForUnrelatedExit(
    AnalyzingShotMarker marker,
    PreviousProcessExit previousExit,
  ) async {
    if (!previousExit.isUnrelatedToShotProcessing) return;
    final String? analyzingShotId = await marker.readPreviousAnalyzingShotId();
    if (analyzingShotId == null || !_ref.mounted) return;
    final bool isStartedShot = _findOrphanedShots().any(
      (Shot shot) =>
          shot.id == analyzingShotId && (shot.analysis?.attemptCount ?? 0) > 0,
    );
    if (!isStartedShot) return;
    await _recorder.recordAttemptReverted(analyzingShotId);
    AppLogger.info(
      _logTag,
      'attempt not counted : shot=$analyzingShotId'
      ' previousExit=${previousExit.reason.name}',
    );
  }

  /// 직전 실행이 끝나지 않은 샷을 분석하던 중 꺼졌으면 그 샷의 꺼진 횟수 +1 > 재개를 늦출지
  /// 샷 처리와 무관한 종료(앱 업데이트·설치, 사용자 종료)는 세지 않고 늦추지 않음
  Future<bool> _recordInterruptedShot(
    AnalyzingShotMarker marker,
    PreviousProcessExit previousExit,
  ) async {
    final String? interruptedShotId = await marker
        .readPreviousAnalyzingShotId();
    if (interruptedShotId == null ||
        previousExit.isUnrelatedToShotProcessing ||
        !_ref.mounted) {
      return false;
    }
    final Shot? interruptedShot = _findOrphanedShots()
        .where((Shot shot) => shot.id == interruptedShotId)
        .firstOrNull;
    if (interruptedShot == null) return false;
    await _recorder.recordInterrupted(interruptedShotId);
    if (!_ref.mounted) return false;
    final LibraryNoticeNotifier notice = _ref.read(
      libraryNoticeProvider.notifier,
    );
    if (_findShot(interruptedShotId)?.analysis?.isPausedByInterruptions ??
        false) {
      notice.showAnalysisPaused(interruptedShotId);
    } else {
      notice.showAnalysisResumedAfterExit(interruptedShotId);
    }
    _ref.read(interruptedPreviousRunCallbackProvider)?.call();
    AppLogger.warning(
      _logTag,
      'previous run ended during analysis : shot=$interruptedShotId'
      ' interrupted=${interruptedShot.analysis!.interruptedAttemptCount + 1}'
      '/${ShotAnalysis.maximumInterruptedAttemptCount}'
      ' previousExit=${previousExit.reason.name}',
    );
    return true;
  }

  /// 재개 지연: 앱이 켜진 직후 분석 폭주로 다시 꺼지지 않게 기다림 (그 사이 새 분석 요청은 바로 진행)
  Future<void> _waitBeforeResumingInterruptedAnalysis() async {
    final Duration resumeDelay = _ref.read(
      interruptedAnalysisResumeDelayProvider,
    );
    AppLogger.info(
      _logTag,
      'resume delayed : seconds=${resumeDelay.inSeconds}',
    );
    await Future<void>.delayed(resumeDelay);
  }

  /// 오래된 샷부터(꺼진 적 있는 샷은 뒤로) 처리: 멈춘 샷은 그대로, 시도 상한 전이면 대기열에, 상한이면 실패
  Future<void> _requeueOrFail(PreviousProcessExit previousExit) async {
    int requeuedCount = 0;
    int exhaustedCount = 0;
    int pausedCount = 0;
    for (final Shot shot in _orderInterruptedShotsLast(_findOrphanedShots())) {
      final ShotAnalysis analysis = shot.analysis!;
      if (analysis.isPausedByInterruptions) {
        pausedCount++;
      } else if (analysis.canRetry) {
        requeuedCount++;
        _enqueueShot(shot);
      } else {
        exhaustedCount++;
        await _failShot(
          shot,
          analysis,
          'retry exhausted > failed : shot=${shot.id}'
          ' attempts=${analysis.attemptCount}/${ShotAnalysis.maximumAttemptCount}',
          previousExit,
        );
      }
    }
    if (requeuedCount + exhaustedCount == 0) return;
    AppLogger.info(
      _logTag,
      'resumed : requeued=$requeuedCount exhausted=$exhaustedCount'
      ' paused=$pausedCount',
    );
  }

  /// 자동 재개 포기 > 실패 기록·알림 (보관함에서 다시 분석 가능)
  Future<void> _failShot(
    Shot shot,
    ShotAnalysis analysis,
    String logMessage,
    PreviousProcessExit previousExit,
  ) async {
    const FailureReason reason = FailureReason.incompleteOperation;
    AppLogger.warning(
      _logTag,
      '$logMessage reason=${reason.name}'
      ' previousExit=${previousExit.reason.name}',
    );
    final ShotLibraryState? library = _ref.read(shotLibraryProvider).value;
    // 저장된 영상 사본 경로 (파일이 없는 저장소는 기록된 경로 그대로)
    final String videoPath =
        library?.resolveFilePath(shot.videoRelativePath) ??
        shot.videoRelativePath;
    _ref
        .read(retryExhaustedCallbackProvider)
        ?.call(
          videoPath: videoPath,
          attemptCount: analysis.attemptCount,
          failureReasonName: reason.name,
        );
    await _recorder.recordFailed(shot.id, reason);
    await DailyAnalysisCharge(_ref).settle(shot.id, hasResult: false);
  }

  Shot? _findShot(String shotId) =>
      _ref.read(shotLibraryProvider).value?.findShot(shotId);

  /// 꺼진 적 있는 샷을 뒤로 (나머지 순서 유지): 다른 샷을 먼저 진행
  static List<Shot> _orderInterruptedShotsLast(List<Shot> shots) => <Shot>[
    for (final Shot shot in shots)
      if (shot.analysis!.interruptedAttemptCount == 0) shot,
    for (final Shot shot in shots)
      if (shot.analysis!.interruptedAttemptCount > 0) shot,
  ];

  /// 대기열에 작업이 없고 삭제 대기도 아닌 pending 샷 (오래된 순)
  List<Shot> _findOrphanedShots() {
    final ShotLibraryState? library = _ref.read(shotLibraryProvider).value;
    if (library == null) return const <Shot>[];
    final Set<String> queuedShotIds = <String>{
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        ?job.shotId,
    };
    final Set<String> hiddenShotIds = _ref
        .read(shotDeletionProvider)
        .hiddenShotIds;
    return <Shot>[
      for (final Shot shot in library.shots.reversed)
        if (shot.analysis?.status == ShotAnalysisStatus.pending &&
            !queuedShotIds.contains(shot.id) &&
            !hiddenShotIds.contains(shot.id))
          shot,
    ];
  }
}
