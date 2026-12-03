import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

/// 앱이 켜져 있는 동안 유지 (홈 화면이 구독)
final backgroundAnalysisCoordinatorProvider =
    Provider<BackgroundAnalysisCoordinator>((Ref ref) {
      final BackgroundAnalysisCoordinator coordinator =
          BackgroundAnalysisCoordinator(ref);
      coordinator._startListening();
      return coordinator;
    });

/// 자동 분석과 보관함 연결: 고른 영상을 샷으로 만들어 대기열에 넣기, 작업 상태를 샷의 분석 기록·격자 칸 진행에 반영,
/// 다시 분석 예약, 끝나지 않은 분석 재예약, 삭제된 샷의 작업 정리, 편집기용 분석 연결 만들기
/// 저장이나 자동 분석을 쓸 수 없는 환경(웹)에서는 아무것도 하지 않음
class BackgroundAnalysisCoordinator {
  BackgroundAnalysisCoordinator(this._ref);

  // 로그 접두사
  static const String _logTag = 'background analysis';

  final Ref _ref;
  bool _hasResumedPendingShots = false;

  AnalysisQueueNotifier get _queue => _ref.read(analysisQueueProvider.notifier);

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 샷 저장과 자동 분석을 모두 쓸 수 있는 환경인지
  bool get isAvailable =>
      _ref.read(isShotLibrarySupportedProvider) && _queue.isAnalysisSupported;

  /// 영상 하나: 샷 만들기(분석 기록 pending) > 대기열에 넣기 > 만든 샷 (만들 수 없으면 null)
  Future<Shot?> importVideo({
    required String sourceVideoPath,
    required double videoAspectRatio,
    bool shouldRunNext = false,
  }) async {
    final ShotLibraryState? library = _readLibrary();
    if (library == null) return null;
    final Shot? shot = await _ref
        .read(shotLibraryProvider.notifier)
        .createAnalyzingShot(
          sourceVideoPath: sourceVideoPath,
          videoAspectRatio: videoAspectRatio,
          content: EditorSession.newVideo(
            defaultStyle: library.defaultStyle,
          ).content,
        );
    if (shot == null || !_ref.mounted) return null;
    _enqueueShot(shot, shouldRunNext: shouldRunNext);
    return shot;
  }

  /// 영상 여러 개: 고른 순서대로 샷을 만들어 대기열에 넣기 (샷을 만들 수 없는 영상은 샷 없이 분석)
  Future<void> importVideos(
    List<String> sourceVideoPaths, {
    required Future<double?> Function(String videoFilePath)
    readVideoAspectRatio,
  }) async {
    for (final String sourceVideoPath in sourceVideoPaths) {
      final Shot? shot = isAvailable
          ? await importVideo(
              sourceVideoPath: sourceVideoPath,
              videoAspectRatio:
                  await readVideoAspectRatio(sourceVideoPath) ??
                  Shot.defaultVideoAspectRatio,
            )
          : null;
      if (!_ref.mounted) return;
      if (shot == null) _queue.enqueue(<String>[sourceVideoPath]);
    }
  }

  /// 편집기가 그 샷의 분석을 따라가고 다시 분석·취소할 연결 (쓸 수 없는 환경이면 null)
  EditorAnalysisLink? createEditorLink(String shotId) {
    if (!isAvailable) return null;
    return EditorAnalysisLink(
      snapshot: analysisQueueProvider.select(
        (List<AnalysisJob> jobs) => _toSnapshot(jobs, shotId),
      ),
      restartAnalysis: () => unawaited(reanalyzeShot(shotId)),
      cancelAnalysis: () => cancelAnalysis(shotId),
    );
  }

  /// 다시 분석: 분석 기록을 pending으로 되돌림 > 대기 줄 맨 앞에 넣기 (그 샷의 이전 작업은 대기열이 뺌)
  Future<void> reanalyzeShot(String shotId) async {
    if (_readLibrary()?.findShot(shotId) == null) return;
    AppLogger.info(_logTag, 'reanalysis requested');
    // 대기열이 시작 시도를 기록하기 전에 기록을 되돌림
    await _recorder.recordRequested(shotId);
    if (!_ref.mounted) return;
    final Shot? shot = _readLibrary()?.findShot(shotId);
    if (shot != null) _enqueueShot(shot, shouldRunNext: true);
  }

  /// 대기·분석 중인 작업 취소 > 분석 기록 지움 (다시 예약되지 않게)
  void cancelAnalysis(String shotId) {
    final AnalysisJob? job = _findShotJob(
      _ref.read(analysisQueueProvider),
      shotId,
    );
    if (job == null || !job.isActive) return;
    AppLogger.info(_logTag, 'cancelled : job=${job.id}');
    _queue.removeShotJobs(<String>{shotId});
    unawaited(_recorder.clearAnalysis(shotId));
  }

  void _startListening() {
    if (!isAvailable) return;
    _ref.listen<List<AnalysisJob>>(analysisQueueProvider, _onQueueChanged);
    _ref.listen<AsyncValue<ShotLibraryState>>(
      shotLibraryProvider,
      (_, AsyncValue<ShotLibraryState> library) =>
          _onLibraryChanged(library.value),
    );
    // 이미 읽힌 보관함 반영 (만드는 중에는 다른 상태를 바꿀 수 없어 한 박자 뒤)
    Future<void>.microtask(() {
      if (_ref.mounted) _onLibraryChanged(_ref.read(shotLibraryProvider).value);
    });
  }

  ShotLibraryState? _readLibrary() =>
      isAvailable ? _ref.read(shotLibraryProvider).value : null;

  /// 저장된 영상 사본으로 분석 (파일이 없는 저장소는 기록된 경로 그대로)
  void _enqueueShot(Shot shot, {bool shouldRunNext = false}) {
    _queue.enqueueForShot(
      shotId: shot.id,
      videoPath:
          _readLibrary()?.resolveFilePath(shot.videoRelativePath) ??
          shot.videoRelativePath,
      shouldRunNext: shouldRunNext,
    );
  }

  /// 대기열 변화: 격자 칸 진행 갱신 > 상태가 바뀐 샷 작업을 분석 기록에 반영
  void _onQueueChanged(
    List<AnalysisJob>? previousJobs,
    List<AnalysisJob> jobs,
  ) {
    _publishProgress(jobs);
    for (final AnalysisJob job in jobs) {
      final String? shotId = job.shotId;
      if (shotId == null) continue;
      final AnalysisJob? previousJob = previousJobs
          ?.where((AnalysisJob previous) => previous.id == job.id)
          .firstOrNull;
      if (previousJob?.status == job.status) continue;
      unawaited(_recordJobStatus(shotId, job));
    }
  }

  /// 작업 상태 > 분석 기록: 시작(시도 +1), 끝(타구·요약), 실패(사유)
  Future<void> _recordJobStatus(String shotId, AnalysisJob job) async {
    final autoTrackResult = job.autoTrackResult;
    switch (job.status) {
      case AnalysisJobStatus.waiting:
        return;
      case AnalysisJobStatus.analyzing:
        await _recorder.recordStarted(shotId);
      case AnalysisJobStatus.finished:
        if (autoTrackResult == null) return;
        await _recorder.recordFinished(
          shotId,
          confirmedFlights: AutoTrackFlightMapper.toFlights(
            autoTrackResult.confirmedShots,
          ),
          possibleShotCount: autoTrackResult.possibleShots.length,
        );
      case AnalysisJobStatus.failed:
        await _recorder.recordFailed(
          shotId,
          job.failureReason ?? FailureReason.unknown,
        );
    }
  }

  void _publishProgress(List<AnalysisJob> jobs) {
    _ref
        .read(shotAnalysisProgressProvider.notifier)
        .replaceAll(<String, ShotAnalysisProgress>{
          for (final AnalysisJob job in jobs)
            if (job.shotId case final String shotId when job.isActive)
              shotId: job.status == AnalysisJobStatus.analyzing
                  ? ShotAnalysisProgress.analyzing(job.progress)
                  : const ShotAnalysisProgress.waiting(),
        });
  }

  /// 보관함 변화: 첫 읽기 때 끝나지 않은 분석 재예약(1회) > 삭제된 샷의 작업 정리
  void _onLibraryChanged(ShotLibraryState? library) {
    if (library == null) return;
    if (!_hasResumedPendingShots) {
      _hasResumedPendingShots = true;
      _resumePendingShots(library);
    }
    final Set<String> deletedShotIds = <String>{
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        if (job.shotId case final String shotId
            when library.findShot(shotId) == null)
          shotId,
    };
    if (deletedShotIds.isNotEmpty) _queue.removeShotJobs(deletedShotIds);
  }

  /// 분석이 끝나지 않은 샷(앱이 도중에 꺼짐): 시도 상한 전이면 오래된 샷부터 다시 대기열에, 상한이면 실패로 기록
  void _resumePendingShots(ShotLibraryState library) {
    int resumedCount = 0;
    int exhaustedCount = 0;
    for (final Shot shot in library.shots.reversed) {
      final ShotAnalysis? analysis = shot.analysis;
      if (analysis == null || analysis.status != ShotAnalysisStatus.pending) {
        continue;
      }
      if (analysis.canRetry) {
        resumedCount++;
        _enqueueShot(shot);
      } else {
        exhaustedCount++;
        unawaited(
          _recorder.recordFailed(shot.id, FailureReason.incompleteOperation),
        );
      }
    }
    if (resumedCount + exhaustedCount == 0) return;
    AppLogger.info(
      _logTag,
      'resumed : requeued=$resumedCount exhausted=$exhaustedCount',
    );
  }

  static AnalysisJob? _findShotJob(List<AnalysisJob> jobs, String shotId) =>
      jobs.where((AnalysisJob job) => job.shotId == shotId).firstOrNull;

  /// 대기열 > 그 샷 작업의 한 시점 (작업이 없으면 idle)
  static EditorAnalysisSnapshot _toSnapshot(
    List<AnalysisJob> jobs,
    String shotId,
  ) {
    final AnalysisJob? job = _findShotJob(jobs, shotId);
    if (job == null) return const EditorAnalysisSnapshot();
    return EditorAnalysisSnapshot(
      phase: switch (job.status) {
        AnalysisJobStatus.waiting => EditorAnalysisPhase.waiting,
        AnalysisJobStatus.analyzing => EditorAnalysisPhase.analyzing,
        AnalysisJobStatus.finished => EditorAnalysisPhase.finished,
        AnalysisJobStatus.failed => EditorAnalysisPhase.failed,
      },
      stage: job.stage,
      progress: job.progress,
      // 대기열 순서가 곧 실행 순서
      waitingAheadCount: job.status == AnalysisJobStatus.waiting
          ? jobs
                .take(jobs.indexOf(job))
                .where((AnalysisJob aheadJob) => aheadJob.isActive)
                .length
          : 0,
      autoTrackResult: job.autoTrackResult,
    );
  }
}
