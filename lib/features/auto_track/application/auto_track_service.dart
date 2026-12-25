import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result_builder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/coarse_scan_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/dense_range_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_gap_bridge_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_landing_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/foot_region_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/model_flight_fallback.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/native_heap_trim.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_resource_releaser.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/dense_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/picked_impact_times.dart';

/// 자동 감지 실행: 소리 분석 > (모델 실행기가 있으면) 학습 모델 경로 > 규칙 방식: 발밑 영역 원본 해상도 판정 > (타구가 없으면) 솎아 읽으며 묶음마다 정지 공 탐색(isolate) > 사라진 구간만 전 프레임 분석(isolate) > 타구 분류 > 카메라 움직임(isolate) > 장면 컷·끊긴 비행 잇기(#177)
/// 모든 읽기에 시간 제한: 소리 실패는 무음으로 계속, 솎아 읽기 실패는 실패로 종료, 구간 읽기 실패는 그 구간만 건너뜀
/// 학습 모델 경로를 쓸 수 없거나 실패하면 로그를 남기고 규칙 방식으로 물러남 (#148), 모델 확정 타구의 비행 점이 0개면 규칙 발사 점으로 대체 (#177)
/// 고른 타격 순간이 있으면 (#313) 소리 대신 그 시각 앞뒤 창만 분석, 저해상도 전체 탐색은 하지 않음 (잔존 확인·판정·궤적 조립은 같음)
class AutoTrackService {
  const AutoTrackService({
    this.ballModelRuntime,
    this.methodSettings = AnalysisMethodSettings.best,
    this.memoryBudgetController,
  });

  // 학습 모델 실행기 (null 이면 규칙 방식만: 웹, 분석 방식 초고속)
  final BallModelRuntime? ballModelRuntime;
  // 학습 모델 경로 찾는 범위·디봇 거르기 길이 (공 찾는 방법은 ballModelRuntime 유무로 결정)
  final AnalysisMethodSettings methodSettings;
  // 기기별 메모리 예산 (#223, null 이면 고정값: 시험·PC 하네스)
  final MemoryBudgetController? memoryBudgetController;

  /// 실제로 쓰는 분석 방식 (모델 실행기가 없으면 규칙 = 초고속)
  AnalysisMethodSettings get effectiveMethodSettings => ballModelRuntime == null
      ? AnalysisMethodSettings.quickest
      : methodSettings;

  // 읽기 1건이 이만큼 답이 없으면 멈춘 것으로 판단 (느린 휴대폰의 정상 읽기는 실패로 보지 않음)
  static const Duration standstillTimeout = Duration(minutes: 3);
  // 시간 제한: 영상 정보, 프레임 묶음 하나
  static const Duration infoTimeout = standstillTimeout;
  static const Duration chunkTimeout = standstillTimeout;
  // 진행률 중 거친 탐색 마무리까지의 끝 (나머지는 구간 분석)
  static const double coarseFinishProgressEnd = 0.75;

  /// 분석 실행 + 내부 판단값 요약 기록 (성공·실패·취소 공통)
  /// 메모리 예산이 있으면 시작 시 등급 선택 > 분석 중 등급 값 사용, 끝나면(성공·실패·취소 공통) 소스 자원 반환 + 주기 재확인 멈춤
  /// pickedImpactTime: 사용자가 고른 타격 순간 (영상 시간축, null 이면 영상 전체 자동 분석)
  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    String videoFileName = 'unknown',
    Duration? pickedImpactTime,
  }) async {
    final MemoryBudgetController? budget = memoryBudgetController;
    if (budget != null) {
      await budget.beginAnalysis(isLowMemoryRetry: run.isLowMemoryRetry);
      run.useMemoryBudget(() => budget.currentSettings);
      run.useMemoryPauseGate(
        isPaused: () => budget.isPausedForMemory.value,
        waitUntilResumed: budget.waitWhilePausedForMemory,
        releaseMemory: () async {
          // 디코더·프레임 캐시·히트맵 모델 세션 (실측 약 230MB)
          await _releaseSourceResources(frameSource, audioSource);
          await ballModelRuntime?.releaseIdleSessions();
          // 위에서 닫은 것의 빈 페이지를 시스템에 돌려줌 (재개까지의 여유를 늘림)
          NativeHeapTrim.run();
        },
      );
    }
    try {
      final AutoTrackResult autoTrackResult = await _analyzeWithDiagnostics(
        frameSource: frameSource,
        audioSource: audioSource,
        run: run,
        videoFileName: videoFileName,
        pickedImpactTime: pickedImpactTime,
      );
      if (run.isStoppedForMemory) throw const AutoTrackOutOfMemoryException();
      return autoTrackResult;
    } catch (error) {
      if (run.isStoppedForMemory && !run.isCancelled) {
        throw const AutoTrackOutOfMemoryException();
      }
      rethrow;
    } finally {
      await _releaseSourceResources(frameSource, audioSource);
      budget?.endAnalysis();
    }
  }

  /// 분석 끝 자원 반환 (프레임 캐시·네이티브 디코더 세션, 같은 소스는 한 번), 반환 실패는 결과에 영향 없음
  static Future<void> _releaseSourceResources(
    SwingFrameSource frameSource,
    SwingAudioSource audioSource,
  ) async {
    for (final Object source in <Object>{frameSource, audioSource}) {
      if (source is! SwingResourceReleaser) continue;
      try {
        await source.releaseAnalysisResources();
      } catch (error) {
        AppLogger.warning(
          autoTrackAnalyzeLogTag,
          'source release failed',
          error: error,
        );
      }
    }
  }

  /// 분석 + 내부 판단값 요약 기록 (성공·실패·취소 공통)
  Future<AutoTrackResult> _analyzeWithDiagnostics({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    required String videoFileName,
    required Duration? pickedImpactTime,
  }) async {
    final AnalysisDiagnosticsRecorder diagnostics = AnalysisDiagnosticsRecorder(
      videoFileName: videoFileName,
    );
    try {
      final AutoTrackResult autoTrackResult = await _analyze(
        frameSource: frameSource,
        audioSource: audioSource,
        run: run,
        diagnostics: diagnostics,
        pickedImpactTime: pickedImpactTime,
      );
      if (autoTrackResult.confirmedShots.isEmpty &&
          autoTrackResult.possibleShots.isEmpty) {
        final String zeroShotLine = run.zeroShotTrace.describe();
        AppLogger.info(autoTrackAnalyzeLogTag, zeroShotLine);
        diagnostics.recordZeroShot(zeroShotLine);
      }
      diagnostics.finishSuccess(autoTrackResult);
      return autoTrackResult;
    } on AutoTrackCancelledException {
      diagnostics.finishCancelled();
      rethrow;
    } catch (error) {
      diagnostics.finishFailed(error);
      rethrow;
    }
  }

  /// 전체 분석: 영상 정보 > 소리(고른 타격 순간이면 그 시각) > 학습 모델(쓰였으면 추론 장치 기록) 또는 발밑 영역 판정, 타구가 없으면 저해상도 전체 탐색 > 궤적 조립
  Future<AutoTrackResult> _analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration? pickedImpactTime,
  }) async {
    final Stopwatch totalWatch = Stopwatch()..start();
    final SwingVideoInfo videoInfo = await _readVideoInfo(
      frameSource,
      run,
      diagnostics,
    );
    run.useVideoDuration(videoInfo.durationSeconds);
    final AnalysisSettings settings = AnalysisSettings.fromVideo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
    );
    final SoundAnalysis sound = pickedImpactTime == null
        ? await SoundAnalysisStage.analyze(audioSource, run, diagnostics)
        : SoundAnalysisStage.pickImpact(
            pickedVideoSeconds:
                pickedImpactTime.inMicroseconds /
                Duration.microsecondsPerSecond,
            videoStartSeconds: videoInfo.videoStartSeconds,
            run: run,
            diagnostics: diagnostics,
          );
    // 학습 모델 결과가 있으면 그것이 판정 (타구 0개면 발밑 영역 판정만 추가), 없으면 규칙 방식
    final List<ImpactCandidate>? modelCandidates =
        await _analyzeWithModelOrNull(frameSource, videoInfo, sound, run);
    if (modelCandidates != null) {
      diagnostics.recordInferenceAccelerator(
        ballModelRuntime!.acceleratorLabel,
      );
    }
    final List<ImpactCandidate> candidates = modelCandidates == null
        ? await _analyzeByRules(
            frameSource: frameSource,
            videoInfo: videoInfo,
            settings: settings,
            sound: sound,
            run: run,
            diagnostics: diagnostics,
            pickedImpactTime: pickedImpactTime,
          )
        // 비행 점 0개 확정 타구는 규칙 발밑 영역 판정의 발사 점으로 대체 (#177)
        : await ModelFlightFallback.fillEmptyFlights(
            modelCandidates: modelCandidates,
            framesPerSecond: videoInfo.framesPerSecond,
            analyzeByRules: () => run.timeStage(
              'modelFlightFallback',
              () => FootRegionStage.analyze(
                frameSource: frameSource,
                videoInfo: videoInfo,
                settings: settings,
                sound: sound,
                run: run,
                diagnostics: diagnostics,
                chunkTimeout: chunkTimeout,
              ),
            ),
          );
    run.throwIfCancelled();
    final AutoTrackResult autoTrackResult = await _buildTrajectories(
      candidates: candidates,
      frameSource: frameSource,
      videoInfo: videoInfo,
      run: run,
      diagnostics: diagnostics,
    );
    run.stageMilliseconds['total'] = totalWatch.elapsedMilliseconds;
    run.report(AutoTrackStage.buildingTrajectory, 1);
    AutoTrackResultLogger.log(autoTrackResult);
    return autoTrackResult;
  }

  /// 궤적 조립: 결과 조립 > 카메라 움직임 > 끊긴 비행 잇기 > 착지 외삽
  Future<AutoTrackResult> _buildTrajectories({
    required List<ImpactCandidate> candidates,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    // 궤적 있는 후보에 임팩트 프레임 기준 카메라 움직임 붙이기 (#135)
    final AutoTrackResult motionResult = await CameraMotionStage.attach(
      trackedResult: AutoTrackResultBuilder.build(
        candidates,
        videoInfo,
        run.stageMilliseconds,
        diagnostics,
      ),
      frameSource: frameSource,
      videoInfo: videoInfo,
      run: run,
      chunkTimeout: chunkTimeout,
    );
    // 장면 컷 뒤 숨김 + 시야 밖으로 나간 공을 하강과 잇기 (#177, 메모리 부족 재시도면 건너뜀 #281)
    final AutoTrackResult bridgedResult = run.isLowMemoryRetry
        ? _skipOptionalStage(motionResult, 'flightGapBridge')
        : await FlightGapBridgeStage.apply(
            trackedResult: motionResult,
            frameSource: frameSource,
            videoInfo: videoInfo,
            run: run,
            chunkTimeout: chunkTimeout,
          );
    // 관측이 끝난 뒤 정점·하강·착지를 원근 비행 맞춤으로 잇기 (#249)
    return FlightLandingStage.apply(
      trackedResult: bridgedResult,
      videoInfo: videoInfo,
      run: run,
    );
  }

  /// 선택 단계 건너뜀 기록 > 결과 그대로
  static AutoTrackResult _skipOptionalStage(
    AutoTrackResult trackedResult,
    String stageName,
  ) {
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'optional stage skipped : stage=$stageName reason=lowMemoryRetry',
    );
    return trackedResult;
  }

  /// 학습 모델 경로 (적용 불가·실패면 null, 실패는 로그 후 규칙 방식으로 물러남, 취소는 그대로 전달)
  Future<List<ImpactCandidate>?> _analyzeWithModelOrNull(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    SoundAnalysis sound,
    AutoTrackRun run,
  ) async {
    final BallModelRuntime? runtime = ballModelRuntime;
    if (runtime == null) return null;
    try {
      return await run.timeStage(
        'model',
        () => BallModelStage.analyze(
          frameSource: frameSource,
          videoInfo: videoInfo,
          sound: sound,
          run: run,
          chunkTimeout: chunkTimeout,
          runtime: runtime,
          methodSettings: methodSettings,
        ),
      );
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        autoTrackAnalyzeLogTag,
        'model path failed > rule fallback',
        error: error,
      );
      return null;
    }
  }

  /// 규칙 방식: 발밑 영역 판정, 타구가 없으면 저해상도 전체 탐색으로 대체
  /// 고른 타격 순간: 발밑 영역을 읽는 소스는 그 창 결과가 전부, 못 읽는 소스는 전체 탐색 뒤 고른 시각 앞뒤만
  Future<List<ImpactCandidate>> _analyzeByRules({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration? pickedImpactTime,
  }) async {
    final List<ImpactCandidate> footCandidates = await FootRegionStage.analyze(
      frameSource: frameSource,
      videoInfo: videoInfo,
      settings: settings,
      sound: sound,
      run: run,
      diagnostics: diagnostics,
      chunkTimeout: chunkTimeout,
    );
    if (footCandidates.isNotEmpty ||
        (pickedImpactTime != null && frameSource is SwingRegionSource)) {
      return footCandidates;
    }
    final List<ImpactCandidate> wholeCandidates = await _analyzeWholeFrames(
      frameSource: frameSource,
      videoInfo: videoInfo,
      settings: settings,
      sound: sound,
      run: run,
      diagnostics: diagnostics,
    );
    if (pickedImpactTime == null) return wholeCandidates;
    final double pickedSeconds =
        pickedImpactTime.inMicroseconds / Duration.microsecondsPerSecond;
    return <ImpactCandidate>[
      for (final ImpactCandidate candidate in wholeCandidates)
        if (PickedImpactTimes.isWithinPickedRange(
          candidate.timeSeconds,
          pickedSeconds,
        ))
          candidate,
    ];
  }

  /// 영상 정보 읽기 (프레임 0장이면 실패)
  Future<SwingVideoInfo> _readVideoInfo(
    SwingFrameSource frameSource,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
  ) async {
    final SwingVideoInfo videoInfo = await run.timeStage(
      'info',
      () => run.guard(frameSource.readVideoInfo(), infoTimeout),
    );
    if (videoInfo.totalFrameCount <= 0) {
      throw const AutoTrackFailedException('video has no frames');
    }
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'video info : fps=${videoInfo.framesPerSecond.toStringAsFixed(2)}'
      ' frames=${videoInfo.totalFrameCount}'
      ' duration=${videoInfo.durationSeconds.toStringAsFixed(2)}s',
    );
    diagnostics.recordVideoInfo(videoInfo);
    return videoInfo;
  }

  /// 저해상도 전체 탐색: 솎아 읽기 > 거친 탐색 마무리 > 구간 분석
  Future<List<ImpactCandidate>> _analyzeWholeFrames({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    final CoarseScan coarseScan = await CoarseScanStage.scanFrames(
      frameSource,
      videoInfo,
      settings,
      run,
      chunkTimeout,
      progressStart: frameSource is SwingRegionSource
          ? FootRegionStage.progressEnd
          : SoundAnalysisStage.soundProgressEnd,
    );
    final CoarseAnalysisResult coarseResult = await CoarseScanStage.finish(
      coarseScan,
      settings,
      videoInfo,
      run,
      diagnostics,
    );
    final List<ImpactCandidate> candidates = await _analyzeDenseRanges(
      frameSource: frameSource,
      videoInfo: videoInfo,
      settings: settings,
      sound: sound,
      coarseScan: coarseScan,
      denseRanges: coarseResult.denseRanges,
      run: run,
      diagnostics: diagnostics,
    );
    AutoTrackResultLogger.logWholeFrameScan(
      restBallCount: coarseResult.restBallCount,
      denseRangeCount: coarseResult.denseRanges.length,
      coarseFrameCount: coarseScan.frameIndices.length,
    );
    return candidates;
  }

  /// 공이 사라진 구간만 전 프레임으로 다시 읽어 분석
  Future<List<ImpactCandidate>> _analyzeDenseRanges({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required CoarseScan coarseScan,
    required List<DenseRange> denseRanges,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final (int rangeIndex, DenseRange range) in denseRanges.indexed) {
      double toProgress(double rangeShare) =>
          coarseFinishProgressEnd +
          (CameraMotionStage.progressStart - coarseFinishProgressEnd) *
              (rangeIndex + rangeShare) /
              denseRanges.length;
      run.report(AutoTrackStage.buildingTrajectory, toProgress(0));
      final List<GrayFrame>? denseFrames = await run.timeStage(
        'denseRead',
        () => DenseRangeReader.readOrNull(
          frameSource,
          range,
          videoInfo,
          run,
          diagnostics,
          chunkTimeout,
          (double share) =>
              run.report(AutoTrackStage.buildingTrajectory, toProgress(share)),
        ),
      );
      if (denseFrames == null) continue;
      candidates.addAll(
        await run.timeStage(
          'denseAnalysis',
          () => tracedCompute(
            DenseAnalyzer.analyze,
            DenseAnalysisInput(
              denseFrames: denseFrames,
              range: range,
              referencePixels: coarseScan.referencePixels!,
              soundTransients: sound.soundTransients,
              hasMeaningfulSoundCandidate: sound.hasMeaningfulSoundCandidate,
              settings: settings,
              videoDurationSeconds: videoInfo.durationSeconds,
            ),
            workName: 'denseAnalyze',
          ),
        ),
      );
    }
    return candidates;
  }
}
