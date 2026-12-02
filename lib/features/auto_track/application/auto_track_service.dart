import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_candidate_mapper.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_shift_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_chunk_scanner.dart';
import 'package:ballpen_shot/features/auto_track/domain/dense_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';

/// 자동 감지 실행: 소리 분석 > 솎아 읽으며 묶음마다 정지 공 탐색(isolate) > 사라진 구간만 전 프레임 분석(isolate) > 타구 분류
/// 모든 읽기에 시간 제한: 소리 실패는 무음으로 계속, 솎아 읽기 실패는 실패로 종료, 구간 읽기 실패는 그 구간만 건너뜀
class AutoTrackService {
  const AutoTrackService();

  // 로그 접두사
  static const String _logTag = 'auto track analyze';
  // 궤적 건전성 보정·강등 로그: [auto track sanity] ...
  static const String _sanityLogTag = 'auto track sanity';

  // 솎아 읽기 묶음 크기 (정지 판정 창 3장의 배수, 진행률 갱신과 취소 확인 단위)
  static const int coarseChunkFrames = 15;
  // 촘촘한 읽기 묶음 크기
  static const int denseChunkFrames = 12;
  // 시간 제한: 영상 정보, 소리 추출, 프레임 묶음 하나
  static const Duration infoTimeout = Duration(seconds: 15);
  static const Duration audioTimeout = Duration(seconds: 20);
  static const Duration chunkTimeout = Duration(seconds: 30);
  // 진행률 구간 끝: 소리, 솎아 읽기+탐색, 거친 탐색 마무리 (나머지는 구간 분석)
  static const double soundProgressEnd = 0.05;
  static const double coarseProgressEnd = 0.7;
  static const double coarseFinishProgressEnd = 0.75;

  /// 분석 실행 + 내부 판단값 요약 기록 (성공·실패·취소 공통)
  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    String videoFileName = 'unknown',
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
      );
      diagnostics.finishSuccess(autoTrackResult);
      return autoTrackResult;
    } on AutoTrackCancelledException {
      diagnostics.finishWithoutResult('cancelled');
      rethrow;
    } catch (error) {
      diagnostics.finishWithoutResult('failed', error: error);
      rethrow;
    }
  }

  /// 전체 분석: 영상 정보 > 소리 > 솎아 읽기 탐색 > 거친 탐색 마무리 > 구간 분석 > 결과 조립
  Future<AutoTrackResult> _analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    final Stopwatch totalWatch = Stopwatch()..start();
    final SwingVideoInfo videoInfo = await _readVideoInfo(
      frameSource,
      run,
      diagnostics,
    );
    final AnalysisSettings settings = AnalysisSettings.fromVideo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
    );
    final _SoundAnalysis sound = await _analyzeSound(
      audioSource,
      run,
      diagnostics,
    );
    final _CoarseScan coarseScan = await _scanCoarseFrames(
      frameSource,
      videoInfo,
      settings,
      run,
    );
    final CoarseAnalysisResult coarseResult = await _finishCoarseAnalysis(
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
    run.throwIfCancelled();
    final AutoTrackResult autoTrackResult = _buildResult(
      candidates,
      videoInfo,
      run.stageMilliseconds,
      diagnostics,
    );
    run.stageMilliseconds['total'] = totalWatch.elapsedMilliseconds;
    run.report(AutoTrackStage.buildingTrajectory, 1);
    AutoTrackResultLogger.log(
      autoTrackResult,
      restBallCount: coarseResult.restBallCount,
      denseRangeCount: coarseResult.denseRanges.length,
      coarseFrameCount: coarseScan.frameIndices.length,
    );
    return autoTrackResult;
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
      _logTag,
      'video info : fps=${videoInfo.framesPerSecond.toStringAsFixed(2)}'
      ' frames=${videoInfo.totalFrameCount}'
      ' duration=${videoInfo.durationSeconds.toStringAsFixed(2)}s',
    );
    diagnostics.recordVideoInfo(videoInfo);
    return videoInfo;
  }

  /// 소리 읽기 + 타구음 후보 찾기 (실패하거나 오래 걸리면 무음으로 계속)
  Future<_SoundAnalysis> _analyzeSound(
    SwingAudioSource audioSource,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
  ) async {
    run.report(AutoTrackStage.readingSound, 0);
    final AudioSamples? audio = await run.timeStage(
      'audio',
      () => _readAudioOrNull(audioSource, run),
    );
    final List<SoundTransient> soundTransients = audio == null
        ? const <SoundTransient>[]
        : await run.timeStage(
            'soundAnalysis',
            () => compute(ImpactSoundFinder.find, audio),
          );
    diagnostics.recordSound(
      hasAudio: audio != null,
      transientCount: soundTransients.length,
    );
    final bool hasMeaningfulSoundCandidate =
        ImpactConfidenceScorer.hasMeaningfulSoundCandidate(soundTransients);
    AppLogger.info(
      _logTag,
      audio == null
          ? 'sound : no audio track (video-only decision)'
          : 'sound : transients=${soundTransients.length}'
                ' meaningful=$hasMeaningfulSoundCandidate (bonus only)',
    );
    return _SoundAnalysis(
      hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
      soundTransients: soundTransients,
    );
  }

  /// 0단계: 일정 간격으로 솎아 읽으며 묶음마다 흔들림 보정 + 정지 공 모양 탐색
  Future<_CoarseScan> _scanCoarseFrames(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AnalysisSettings settings,
    AutoTrackRun run,
  ) async {
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    final List<List<BallShape>> shapesByWindow = <List<BallShape>>[];
    final List<int> frameIndices = CoarseAnalyzer.listCoarseFrameIndices(
      settings: settings,
      totalFrameCount: videoInfo.totalFrameCount,
    );
    Uint8List? referencePixels;
    for (
      int chunkStart = 0;
      chunkStart < frameIndices.length;
      chunkStart += coarseChunkFrames
    ) {
      final int chunkEnd = _min(
        chunkStart + coarseChunkFrames,
        frameIndices.length,
      );
      run.report(
        AutoTrackStage.findingImpact,
        soundProgressEnd +
            (coarseProgressEnd - soundProgressEnd) *
                chunkStart /
                frameIndices.length,
      );
      final List<GrayFrame> chunkFrames = await _readCoarseChunk(
        frameSource,
        videoInfo,
        run,
        frameIndices.sublist(chunkStart, chunkEnd),
        chunkStart,
      );
      referencePixels ??= chunkFrames.first.pixels;
      final Uint8List chunkReferencePixels = referencePixels;
      final CoarseChunkResult chunkResult = await run.timeStage(
        'coarseScan',
        () => compute(
          CoarseChunkScanner.scan,
          CoarseChunkInput(
            frames: chunkFrames,
            referencePixels: chunkReferencePixels,
            startShiftX: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftX,
            startShiftY: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftY,
          ),
        ),
      );
      alignedFrames.addAll(chunkResult.alignedFrames);
      shapesByWindow.addAll(chunkResult.shapesByWindow);
    }
    return _CoarseScan(
      frameIndices: frameIndices,
      alignedFrames: alignedFrames,
      shapesByWindow: shapesByWindow,
      referencePixels: referencePixels,
    );
  }

  /// 솎아 읽기 묶음 하나 읽기 (빈 결과면 실패)
  Future<List<GrayFrame>> _readCoarseChunk(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    List<int> chunkFrameIndices,
    int chunkStart,
  ) async {
    final List<GrayFrame> chunkFrames = await run.timeStage(
      'coarseRead',
      () => run.guard(
        frameSource.readGrayFrames(chunkFrameIndices, videoInfo),
        chunkTimeout,
      ),
    );
    if (chunkFrames.isEmpty) {
      AppLogger.error(
        _logTag,
        'frame read returned nothing : chunkStart=$chunkStart',
      );
      throw const AutoTrackFailedException('frame read returned nothing');
    }
    return chunkFrames;
  }

  /// 거친 탐색 마무리: 정지 공 확정 > 전 프레임 분석할 구간 선정
  Future<CoarseAnalysisResult> _finishCoarseAnalysis(
    _CoarseScan coarseScan,
    AnalysisSettings settings,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
  ) async {
    run.report(AutoTrackStage.findingImpact, coarseProgressEnd);
    final CoarseAnalysisResult coarseResult = await run.timeStage(
      'coarseFinish',
      () => compute(
        CoarseAnalyzer.analyze,
        CoarseAnalysisInput(
          alignedFrames: coarseScan.alignedFrames,
          shapesByWindow: coarseScan.shapesByWindow,
          settings: settings,
          totalFrameCount: videoInfo.totalFrameCount,
        ),
      ),
    );
    AppLogger.info(
      _logTag,
      'coarse done : frames=${coarseScan.frameIndices.length}'
      ' restBalls=${coarseResult.restBallCount}'
      ' ranges=${coarseResult.denseRanges.length}',
    );
    diagnostics.recordCoarse(
      frameCount: coarseScan.frameIndices.length,
      restBallCount: coarseResult.restBallCount,
      rangeCount: coarseResult.denseRanges.length,
    );
    return coarseResult;
  }

  /// 공이 사라진 구간만 전 프레임으로 다시 읽어 분석
  Future<List<ImpactCandidate>> _analyzeDenseRanges({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required _SoundAnalysis sound,
    required _CoarseScan coarseScan,
    required List<DenseRange> denseRanges,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final (int rangeIndex, DenseRange range) in denseRanges.indexed) {
      double toProgress(double rangeShare) =>
          coarseFinishProgressEnd +
          (1 - coarseFinishProgressEnd) *
              (rangeIndex + rangeShare) /
              denseRanges.length;
      run.report(AutoTrackStage.buildingTrajectory, toProgress(0));
      final List<GrayFrame>? denseFrames = await run.timeStage(
        'denseRead',
        () => _readRangeOrNull(
          frameSource,
          range,
          videoInfo,
          run,
          diagnostics,
          (double share) =>
              run.report(AutoTrackStage.buildingTrajectory, toProgress(share)),
        ),
      );
      if (denseFrames == null) continue;
      candidates.addAll(
        await run.timeStage(
          'denseAnalysis',
          () => compute(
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
          ),
        ),
      );
    }
    return candidates;
  }

  Future<AudioSamples?> _readAudioOrNull(
    SwingAudioSource audioSource,
    AutoTrackRun run,
  ) async {
    try {
      return await run.guard(audioSource.readAudioSamples(), audioTimeout);
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(_logTag, 'audio skipped', error: error);
      return null;
    }
  }

  /// 한 구간의 전 프레임 읽기. 읽기에 실패하면 그 구간만 포기(null)
  Future<List<GrayFrame>?> _readRangeOrNull(
    SwingFrameSource frameSource,
    DenseRange range,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
    ValueChanged<double> onRangeProgress,
  ) async {
    final List<int> frameIndices = <int>[
      for (
        int frameIndex = range.firstFrameIndex;
        frameIndex <= range.lastFrameIndex;
        frameIndex++
      )
        frameIndex,
    ];
    final List<GrayFrame> frames = <GrayFrame>[];
    try {
      for (
        int chunkStart = 0;
        chunkStart < frameIndices.length;
        chunkStart += denseChunkFrames
      ) {
        final int chunkEnd = _min(
          chunkStart + denseChunkFrames,
          frameIndices.length,
        );
        frames.addAll(
          await run.guard(
            frameSource.readGrayFrames(
              frameIndices.sublist(chunkStart, chunkEnd),
              videoInfo,
            ),
            chunkTimeout,
          ),
        );
        onRangeProgress(chunkEnd / frameIndices.length);
      }
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'range skipped : frames=${range.firstFrameIndex}-${range.lastFrameIndex}',
        error: error,
      );
      diagnostics.recordRangeReadProblem(
        firstFrameIndex: range.firstFrameIndex,
        lastFrameIndex: range.lastFrameIndex,
        requestedCount: frameIndices.length,
        readCount: frames.length,
        error: error,
      );
      return null;
    }
    if (frames.length != frameIndices.length) {
      AppLogger.warning(
        _logTag,
        'range frame count mismatch : requested=${frameIndices.length} read=${frames.length}',
      );
      diagnostics.recordRangeReadProblem(
        firstFrameIndex: range.firstFrameIndex,
        lastFrameIndex: range.lastFrameIndex,
        requestedCount: frameIndices.length,
        readCount: frames.length,
      );
      return null;
    }
    return frames;
  }

  /// 후보 > 확인된 타구(발사 확인 + 신뢰도 높음)와 후보(그 아래)로 나눠 시간순 정렬
  AutoTrackResult _buildResult(
    List<ImpactCandidate> candidates,
    SwingVideoInfo videoInfo,
    Map<String, int> stageMilliseconds,
    AnalysisDiagnosticsRecorder diagnostics,
  ) {
    final Duration videoDuration = Duration(
      microseconds: (videoInfo.durationSeconds * Duration.microsecondsPerSecond)
          .round(),
    );
    final List<AutoTrackCandidate> confirmedShots = <AutoTrackCandidate>[];
    final List<AutoTrackCandidate> possibleShots = <AutoTrackCandidate>[];
    for (final ImpactCandidate candidate
        in ImpactConfidenceScorer.rankCandidates(candidates)) {
      final AutoTrackCandidate mapped = AutoTrackCandidateMapper.toCandidate(
        candidate,
        videoDuration,
      );
      if (ImpactConfidenceScorer.isConfirmedShot(candidate)) {
        confirmedShots.add(mapped);
        _logCandidateDecision(candidate, 'confirmed', diagnostics);
      } else if (candidate.confidence >=
          ImpactConfidenceScorer.reviewConfidence) {
        possibleShots.add(mapped);
        _logCandidateDecision(
          candidate,
          _describeDemotion(candidate),
          diagnostics,
        );
      } else {
        _logCandidateDecision(
          candidate,
          'dropped (low confidence)',
          diagnostics,
        );
      }
    }
    int byTime(AutoTrackCandidate first, AutoTrackCandidate second) =>
        first.impactTime.compareTo(second.impactTime);
    return AutoTrackResult(
      confirmedShots: confirmedShots..sort(byTime),
      possibleShots: possibleShots..sort(byTime),
      framesPerSecond: videoInfo.framesPerSecond,
      stageMilliseconds: stageMilliseconds,
    );
  }

  /// 후보가 확정이 아닌 이유: 건전성 강등, 발사 미확인·낮은 점수로 후보
  String _describeDemotion(ImpactCandidate candidate) {
    final String? sanityDemotionReason =
        candidate.trajectorySanity?.demotionReason;
    if (sanityDemotionReason != null) {
      return 'demoted to possible (trajectory sanity: $sanityDemotionReason)';
    }
    return 'possible';
  }

  /// 후보 판정 한 줄: 시각, 종류, 신뢰도, 타구음 점수, 판정
  void _logCandidateDecision(
    ImpactCandidate candidate,
    String decision,
    AnalysisDiagnosticsRecorder diagnostics,
  ) {
    diagnostics.recordCandidate(candidate, decision);
    _logTrajectorySanity(candidate);
    AppLogger.info(
      _logTag,
      'candidate : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
      ' kind=${candidate.kind.name}'
      ' confidence=${candidate.confidence.toStringAsFixed(2)}'
      ' click=${candidate.clickScore.toStringAsFixed(2)}'
      ' meaningfulSound=${candidate.hasMeaningfulSoundCandidate}'
      '${candidate.launchRejectionReason == null ? '' : ' rejectedLaunch=${candidate.launchRejectionReason}'}'
      ' > $decision',
    );
  }

  /// 궤적 건전성 이상이 있었던 후보만: 이상 사유, 보정 전후 값, 강등 사유
  void _logTrajectorySanity(ImpactCandidate candidate) {
    final TrajectorySanityReport? report = candidate.trajectorySanity;
    if (report == null || !report.hasIssue) return;
    final String candidateTime = candidate.timeSeconds.toStringAsFixed(2);
    AppLogger.warning(
      _sanityLogTag,
      't=${candidateTime}s issues : ${report.issueDescriptions.join(' ; ')}'
      ' corrected=${report.correctedPointCount}'
      ' demoted=${report.demotionReason ?? 'no'}',
    );
    for (final String note in report.correctionNotes) {
      AppLogger.info(_sanityLogTag, 't=${candidateTime}s $note');
    }
  }

  static int _min(int first, int second) => first < second ? first : second;
}

/// 소리 분석 결과: 의미 있는 타구음 후보 유무, 타구음 후보
class _SoundAnalysis {
  const _SoundAnalysis({
    required this.hasMeaningfulSoundCandidate,
    required this.soundTransients,
  });

  final bool hasMeaningfulSoundCandidate;
  final List<SoundTransient> soundTransients;
}

/// 솎아 읽기 결과: 읽은 프레임 번호, 보정된 프레임, 창별 공 모양, 첫 프레임 기준 픽셀
class _CoarseScan {
  const _CoarseScan({
    required this.frameIndices,
    required this.alignedFrames,
    required this.shapesByWindow,
    required this.referencePixels,
  });

  final List<int> frameIndices;
  final List<AlignedFrame> alignedFrames;
  final List<List<BallShape>> shapesByWindow;
  final Uint8List? referencePixels;
}
