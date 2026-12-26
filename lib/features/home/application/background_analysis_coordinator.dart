import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_limit/application/reserved_new_video_count_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:ballpen_shot/features/home/application/orphaned_analysis_resumer.dart';
import 'package:ballpen_shot/features/home/application/shot_analysis_job_reader.dart';
import 'package:ballpen_shot/features/home/application/shot_analysis_job_recorder.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/video_import/application/free_disk_space_reader.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_runner.dart';

/// 앱이 켜져 있는 동안 유지 (홈 화면이 구독)
final backgroundAnalysisCoordinatorProvider =
    Provider<BackgroundAnalysisCoordinator>((Ref ref) {
      final BackgroundAnalysisCoordinator coordinator =
          BackgroundAnalysisCoordinator(ref);
      coordinator._startListening();
      return coordinator;
    });

/// 자동 분석과 보관함 연결: 고른 영상을 샷으로 만들어 대기열에 넣기, 작업 상태를 샷의 분석 기록·격자 칸 진행에 반영,
/// 다시 분석 예약(편집기 1개·보관함 여러 개), 대기열에 없는 끝나지 않은 분석 재예약, 삭제 대기·삭제된 샷의 작업 정리, 편집기용 분석 연결 만들기
/// 저장이나 자동 분석을 쓸 수 없는 환경(웹)에서는 아무것도 하지 않음
class BackgroundAnalysisCoordinator {
  BackgroundAnalysisCoordinator(this._ref);

  // 로그 접두사
  static const String _logTag = 'background analysis';

  final Ref _ref;
  // 샷 기록을 바꾼 뒤 대기열에 넣기 전인 요청 수 (그 사이 보관함 변화로 같은 샷을 두 번 넣지 않게)
  int _requestsInFlightCount = 0;
  // 영상 가져오기는 한 번에 하나씩 (뒤에 온 요청은 앞이 끝난 뒤)
  Future<void> _importTail = Future<void>.value();

  late final OrphanedAnalysisResumer _orphanedResumer = OrphanedAnalysisResumer(
    _ref,
    enqueueShot: _enqueueShot,
    hasRequestInFlight: () => _requestsInFlightCount > 0,
  );

  late final ShotAnalysisJobRecorder _jobRecorder = ShotAnalysisJobRecorder(
    _ref,
  );

  AnalysisQueueNotifier get _queue => _ref.read(analysisQueueProvider.notifier);

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  /// 샷 저장과 자동 분석을 모두 쓸 수 있는 환경인지
  bool get isAvailable =>
      _ref.read(isShotLibrarySupportedProvider) && _queue.isAnalysisSupported;

  ReservedNewVideoCountNotifier get _reservation =>
      _ref.read(reservedNewVideoCountProvider.notifier);

  /// 영상 하나: 남은 분석 수 1개를 잡아 둠 > 샷 만들기 > 만든 샷 (만들 수 없으면 null)
  Future<Shot?> importVideo({
    required String sourceVideoPath,
    required double videoAspectRatio,
    bool shouldRunNext = false,
    AnalysisRange? analysisRange,
  }) async {
    _reservation.reserve(1);
    try {
      return await _importShot(
        sourceVideoPath: sourceVideoPath,
        videoAspectRatio: videoAspectRatio,
        shouldRunNext: shouldRunNext,
        analysisRange: analysisRange,
      );
    } finally {
      if (_ref.mounted) _reservation.release(1);
    }
  }

  /// 샷 만들기(분석 기록 pending) > 대기열에 넣기
  Future<Shot?> _importShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    bool shouldRunNext = false,
    AnalysisRange? analysisRange,
  }) async {
    if (_readLibrary() == null) return null;
    return _runRequest(() async {
      final bool isMirrored = await _ref
          .read(newShotMirrorProvider.notifier)
          .readIsMirrored();
      // 저장된 등급을 읽은 뒤에 기본 선을 정함 (구매자의 선이 투어로 바뀌지 않게)
      await _ref.read(featureAccessProvider.notifier).restored;
      final Shot? shot = await _ref
          .read(shotLibraryProvider.notifier)
          .createAnalyzingShot(
            sourceVideoPath: sourceVideoPath,
            videoAspectRatio: videoAspectRatio,
            content: EditorSession.newVideo(
              defaultStyle: _ref.read(newVideoStyleProvider),
              isMirrored: isMirrored,
            ).content,
            analysisRange: analysisRange,
          );
      if (shot == null || !_ref.mounted) return null;
      _enqueueShot(shot, shouldRunNext: shouldRunNext);
      return shot;
    });
  }

  /// 영상 여러 개: 고른 순서대로 하나씩 샷을 만들어 대기열에 넣기 (샷 저장이 실패하면 거기서 멈추고 안내)
  /// 가져오는 동안 분석 시작은 미룸. 진행·취소·저장 공간 확인은 VideoImportRunner, 이미 가져오는 중이면 끝난 뒤 이어서 (겹치지 않게)
  Future<void> importVideos(
    List<String> sourceVideoPaths, {
    required Future<double?> Function(String videoFilePath)
    readVideoAspectRatio,
  }) {
    // 요청 즉시 전부 잡아 두고 샷이 생길 때마다 하나씩 풂 (샷은 대기열에서 셈)
    int reservedCount = sourceVideoPaths.length;
    _reservation.reserve(reservedCount);
    final Future<void> previousImport = _importTail;
    final Future<void> imported = previousImport.then(
      (_) => _queue.holdStartWhile(
        () => VideoImportRunner(
          notifier: _ref.read(videoImportProvider.notifier),
          diskSpaceReader: _ref.read(freeDiskSpaceReaderProvider),
          isActive: () => _ref.mounted,
          importOne: (String sourceVideoPath) async {
            // 보관함이 없는 환경(웹)만 샷 없이 분석, 그 밖의 저장 실패는 조용히 넘기지 않음 (#499)
            if (!isAvailable) {
              _queue.enqueue(<String>[sourceVideoPath]);
              return ImportedVideoResult.analyzedOnly;
            }
            final Shot? shot = await _importShot(
              sourceVideoPath: sourceVideoPath,
              videoAspectRatio:
                  await readVideoAspectRatio(sourceVideoPath) ??
                  Shot.defaultVideoAspectRatio,
            );
            if (shot != null && _ref.mounted) {
              reservedCount--;
              _reservation.release(1);
            }
            return shot == null
                ? ImportedVideoResult.saveFailed
                : ImportedVideoResult.savedAsShot;
          },
        ).run(sourceVideoPaths),
      ),
    );
    // 취소·저장 실패로 못 가져온 영상은 남은 수에 되돌림
    final Future<void> thisImport = imported.whenComplete(() {
      if (_ref.mounted) _reservation.release(reservedCount);
    });
    // 앞 실행이 실패해도 다음 요청은 이어서
    _importTail = thisImport.catchError((Object _) {});
    return thisImport;
  }

  /// 편집기가 그 샷의 분석을 따라가고 다시 분석·취소할 연결 (쓸 수 없는 환경이면 null)
  EditorAnalysisLink? createEditorLink(String shotId) {
    if (!isAvailable) return null;
    return EditorAnalysisLink(
      snapshot: analysisQueueProvider.select(
        (List<AnalysisJob> jobs) =>
            ShotAnalysisJobReader.toEditorSnapshot(jobs, shotId),
      ),
      restartAnalysis: () => unawaited(reanalyzeShot(shotId)),
      cancelAnalysis: () => cancelAnalysis(shotId),
    );
  }

  /// 편집기 다시 분석: 대기 줄 맨 앞 (그 샷의 이전 작업은 대기열이 뺌), 결과는 저장된 궤적이 있으면 적용 대기
  Future<void> reanalyzeShot(String shotId) async {
    AppLogger.info(_logTag, 'reanalysis requested');
    await _requestAnalysis(
      shotId,
      shouldReplaceFlights: false,
      shouldRunNext: true,
    );
  }

  /// 거듭 꺼져 멈춘 샷 이어 하기: 낮은 메모리 설정으로 대기 줄 맨 앞 (#526)
  Future<void> resumePausedShot(String shotId) async {
    AppLogger.info(_logTag, 'paused shot resumed');
    await _runRequest(() async {
      await _recorder.recordPausedResumed(shotId);
      if (!_ref.mounted) return;
      final Shot? shot = _readLibrary()?.findShot(shotId);
      if (shot != null) _enqueueShot(shot, shouldRunNext: true);
    });
  }

  /// 보관함 다시 분석: 받은 순서대로 대기 줄 끝에, 끝나면 확인된 타구로 궤적 교체 (이미 대기·분석 중인 샷은 건너뜀)
  Future<void> reanalyzeShots(List<String> shotIds) async {
    final Set<String> activeShotIds = ShotAnalysisJobReader.toProgressByShotId(
      _ref.read(analysisQueueProvider),
    ).keys.toSet();
    final List<String> requestedShotIds = <String>[
      for (final String shotId in shotIds)
        if (!activeShotIds.contains(shotId)) shotId,
    ];
    AppLogger.info(
      _logTag,
      'bulk reanalysis requested : count=${requestedShotIds.length}'
      ' skipped=${shotIds.length - requestedShotIds.length}',
    );
    for (final String shotId in requestedShotIds) {
      await _requestAnalysis(
        shotId,
        shouldReplaceFlights: true,
        shouldRunNext: false,
      );
      if (!_ref.mounted) return;
    }
  }

  /// 다시 분석 공통: 분석 기록을 pending으로 되돌림 > 대기열에 넣기 (기존 궤적은 끝날 때까지 그대로)
  Future<void> _requestAnalysis(
    String shotId, {
    required bool shouldReplaceFlights,
    required bool shouldRunNext,
  }) async {
    if (_readLibrary()?.findShot(shotId) == null) return;
    await _runRequest(() async {
      // 대기열이 시작 시도를 기록하기 전에 기록을 되돌림
      await _recorder.recordRequested(
        shotId,
        shouldReplaceFlights: shouldReplaceFlights,
      );
      if (!_ref.mounted) return;
      final Shot? shot = _readLibrary()?.findShot(shotId);
      if (shot != null) _enqueueShot(shot, shouldRunNext: shouldRunNext);
    });
  }

  /// 기록 변경 > 대기열 넣기 요청 하나 (진행 중에는 대기열 밖 pending 샷 재예약을 미룸, 성공·실패 공통)
  Future<T> _runRequest<T>(Future<T> Function() request) async {
    _requestsInFlightCount++;
    try {
      return await request();
    } finally {
      _requestsInFlightCount--;
    }
  }

  /// 대기·분석 중인 작업 취소 > 분석 기록 지움 (다시 예약되지 않게)
  void cancelAnalysis(String shotId) {
    final AnalysisJob? job = ShotAnalysisJobReader.findShotJob(
      _ref.read(analysisQueueProvider),
      shotId,
    );
    if (job == null || !job.isActive) return;
    AppLogger.info(_logTag, 'cancelled : job=${job.id}');
    _queue.removeShotJobs(<String>{shotId});
    unawaited(_runRequest(() => _recorder.clearAnalysis(shotId)));
  }

  /// 진행 중인 분석 모두 취소 (앱 밖 진행 알림의 취소 버튼, #152)
  void cancelAllAnalyses() {
    final List<AnalysisJob> activeJobs = <AnalysisJob>[
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        if (job.isActive) job,
    ];
    AppLogger.info(_logTag, 'all cancelled : count=${activeJobs.length}');
    for (final AnalysisJob job in activeJobs) {
      final String? shotId = job.shotId;
      if (shotId != null) {
        cancelAnalysis(shotId);
      } else {
        _queue.cancel(job.id);
      }
    }
  }

  void _startListening() {
    if (!isAvailable) return;
    _ref.listen<List<AnalysisJob>>(analysisQueueProvider, _onQueueChanged);
    _ref.listen<AsyncValue<ShotLibraryState>>(
      shotLibraryProvider,
      (_, AsyncValue<ShotLibraryState> library) =>
          _onLibraryChanged(library.value),
    );
    _ref.listen<Set<String>>(
      shotDeletionProvider.select(
        (ShotDeletionState deletion) => deletion.hiddenShotIds,
      ),
      _onHiddenShotsChanged,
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
      isLowMemoryRetry: shot.analysis?.hasUsedLowMemoryRetry ?? false,
      analysisRange: shot.analysis?.analysisRange,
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
      unawaited(_jobRecorder.recordJobStatus(shotId, job));
    }
  }

  void _publishProgress(List<AnalysisJob> jobs) {
    _ref
        .read(shotAnalysisProgressProvider.notifier)
        .replaceAll(ShotAnalysisJobReader.toProgressByShotId(jobs));
  }

  /// 보관함 변화: 대기열에 없는 끝나지 않은 분석 재예약 > 삭제된 샷의 작업 정리 > 직접 선을 그린 샷의 '못 찾음' 결과 정리
  void _onLibraryChanged(ShotLibraryState? library) {
    if (library == null) return;
    if (_requestsInFlightCount == 0) unawaited(_orphanedResumer.resume());
    final Set<String> deletedShotIds = <String>{
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        if (job.shotId case final String shotId
            when library.findShot(shotId) == null)
          shotId,
    };
    if (deletedShotIds.isNotEmpty) _queue.removeShotJobs(deletedShotIds);
    // 못 찾았던 샷에 직접 선을 그리면 '찾지 못했어요' 카드도 치움
    final Set<String> handDrawnShotIds = <String>{
      for (final AnalysisJob job in _ref.read(analysisQueueProvider))
        if (!job.isActive && job.outcome == AnalysisJobOutcome.notFound)
          if (job.shotId case final String shotId
              when library.findShot(shotId)?.content.hasDrawnLine ?? false)
            shotId,
    };
    if (handDrawnShotIds.isNotEmpty) _queue.removeShotJobs(handDrawnShotIds);
  }

  /// 삭제 대기 변화: 새로 숨긴 샷의 작업 빼기(분석 기록은 남기고 끊긴 시도는 세지 않음) > 되돌려 다시 보이는 샷 중 분석이 끝나지 않은 샷 다시 대기열에
  /// 실제 삭제된 샷은 보관함에 없어 건너뜀
  void _onHiddenShotsChanged(
    Set<String>? previousHiddenShotIds,
    Set<String> hiddenShotIds,
  ) {
    final Set<String> previous = previousHiddenShotIds ?? const <String>{};
    final Set<String> newlyHiddenShotIds = hiddenShotIds.difference(previous);
    if (newlyHiddenShotIds.isNotEmpty) {
      AppLogger.info(
        _logTag,
        'jobs removed for deletion : count=${newlyHiddenShotIds.length}',
      );
      // 분석 중이던 샷은 그 시도 -1 (대기 중이던 샷은 센 시도가 없음)
      final String? analyzingShotId = AnalyzingShotMarker.findAnalyzingShotId(
        _ref.read(analysisQueueProvider),
      );
      _queue.removeShotJobs(newlyHiddenShotIds);
      if (newlyHiddenShotIds.contains(analyzingShotId)) {
        unawaited(_jobRecorder.revertAttempt(analyzingShotId!));
      }
    }
    for (final String shotId in previous.difference(hiddenShotIds)) {
      final Shot? shot = _readLibrary()?.findShot(shotId);
      final ShotAnalysis? analysis = shot?.analysis;
      if (analysis?.status == ShotAnalysisStatus.pending &&
          !analysis!.isPausedByInterruptions) {
        _enqueueShot(shot!);
      }
    }
  }
}
