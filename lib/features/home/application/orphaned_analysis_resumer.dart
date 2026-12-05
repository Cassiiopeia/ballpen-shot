import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

/// 끝나지 않은 분석 재예약: 대기열에 작업이 없는데 pending 인 샷(앱이 도중에 꺼짐, 대기열 밖에서 만든 샷)을 다시 대기열에 넣거나 실패로 기록
/// 순서: 직전 종료가 샷 처리와 무관하면 시도 되돌림(앱 실행당 한 번) > 시도 상한 전이면 오래된 샷부터 재예약, 상한이면 실패 기록·알림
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
  // 직전 종료 사유를 시도 횟수에 반영했는지 (앱 실행당 한 번)
  bool _isPreviousExitApplied = false;
  // 재예약 처리 중 (같은 샷을 두 번 처리하지 않게)
  bool _isResuming = false;

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 재예약 실행: 직전 종료 사유를 기다린 뒤 보관함을 다시 읽어 처리 (그 사이 요청이 생기면 미룸)
  Future<void> resume() async {
    if (_isResuming) return;
    _isResuming = true;
    try {
      final PreviousProcessExit previousExit = await _readPreviousExit();
      if (!_ref.mounted || _hasRequestInFlight()) return;
      if (!_isPreviousExitApplied) {
        _isPreviousExitApplied = true;
        await _revertAttemptsForUnrelatedExit(previousExit);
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

  /// 샷 처리와 무관한 종료면 대상 샷의 시도 -1 (그 시작으로 올린 횟수)
  Future<void> _revertAttemptsForUnrelatedExit(
    PreviousProcessExit previousExit,
  ) async {
    if (!previousExit.isUnrelatedToShotProcessing) return;
    final List<Shot> startedShots = <Shot>[
      for (final Shot shot in _findOrphanedShots())
        if ((shot.analysis?.attemptCount ?? 0) > 0) shot,
    ];
    for (final Shot shot in startedShots) {
      await _recorder.recordAttemptReverted(shot.id);
    }
    if (startedShots.isEmpty) return;
    AppLogger.info(
      _logTag,
      'attempts not counted : shots=${startedShots.length}'
      ' previousExit=${previousExit.reason.name}',
    );
  }

  /// 상한 전이면 오래된 샷부터 대기열에, 상한이면 실패로 기록
  Future<void> _requeueOrFail(PreviousProcessExit previousExit) async {
    int requeuedCount = 0;
    int exhaustedCount = 0;
    for (final Shot shot in _findOrphanedShots()) {
      final ShotAnalysis analysis = shot.analysis!;
      if (analysis.canRetry) {
        requeuedCount++;
        _enqueueShot(shot);
      } else {
        exhaustedCount++;
        await _failExhaustedShot(shot, analysis, previousExit);
      }
    }
    if (requeuedCount + exhaustedCount == 0) return;
    AppLogger.info(
      _logTag,
      'resumed : requeued=$requeuedCount exhausted=$exhaustedCount',
    );
  }

  Future<void> _failExhaustedShot(
    Shot shot,
    ShotAnalysis analysis,
    PreviousProcessExit previousExit,
  ) async {
    const FailureReason reason = FailureReason.incompleteOperation;
    AppLogger.warning(
      _logTag,
      'retry exhausted > failed : shot=${shot.id} attempts=${analysis.attemptCount}'
      '/${ShotAnalysis.maximumAttemptCount} reason=${reason.name}'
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
  }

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
