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

  Future<AutoTrackResult> _analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) async {
    final Stopwatch totalWatch = Stopwatch()..start();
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
    final AnalysisSettings settings = AnalysisSettings.fromVideo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
    );
    // 소리 (실패하거나 오래 걸리면 무음으로 계속)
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
    AppLogger.info(
      _logTag,
      audio == null
          ? 'sound : silent (no audio)'
          : 'sound : transients=${soundTransients.length}',
    );
    // 0단계: 일정 간격으로 솎아 읽으며 묶음마다 흔들림 보정 + 정지 공 모양 탐색
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    final List<List<BallShape>> shapesByWindow = <List<BallShape>>[];
    final List<int> coarseFrameIndices = CoarseAnalyzer.listCoarseFrameIndices(
      settings: settings,
      totalFrameCount: videoInfo.totalFrameCount,
    );
    Uint8List? referencePixels;
    for (
      int chunkStart = 0;
      chunkStart < coarseFrameIndices.length;
      chunkStart += coarseChunkFrames
    ) {
      final int chunkEnd = _min(
        chunkStart + coarseChunkFrames,
        coarseFrameIndices.length,
      );
      run.report(
        AutoTrackStage.findingImpact,
        soundProgressEnd +
            (coarseProgressEnd - soundProgressEnd) *
                chunkStart /
                coarseFrameIndices.length,
      );
      final List<GrayFrame> chunkFrames = await run.timeStage(
        'coarseRead',
        () => run.guard(
          frameSource.readGrayFrames(
            coarseFrameIndices.sublist(chunkStart, chunkEnd),
            videoInfo,
          ),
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
      referencePixels ??= chunkFrames.first.pixels;
      final CoarseChunkResult chunkResult = await run.timeStage(
        'coarseScan',
        () => compute(
          CoarseChunkScanner.scan,
          CoarseChunkInput(
            frames: chunkFrames,
            referencePixels: referencePixels!,
            startShiftX: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftX,
            startShiftY: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftY,
          ),
        ),
      );
      alignedFrames.addAll(chunkResult.alignedFrames);
      shapesByWindow.addAll(chunkResult.shapesByWindow);
    }
    run.report(AutoTrackStage.findingImpact, coarseProgressEnd);
    final CoarseAnalysisResult coarseResult = await run.timeStage(
      'coarseFinish',
      () => compute(
        CoarseAnalyzer.analyze,
        CoarseAnalysisInput(
          alignedFrames: alignedFrames,
          shapesByWindow: shapesByWindow,
          soundTransients: soundTransients,
          settings: settings,
          totalFrameCount: videoInfo.totalFrameCount,
        ),
      ),
    );
    AppLogger.info(
      _logTag,
      'coarse done : frames=${coarseFrameIndices.length}'
      ' restBalls=${coarseResult.restBallCount}'
      ' ranges=${coarseResult.denseRanges.length}',
    );
    diagnostics.recordCoarse(
      frameCount: coarseFrameIndices.length,
      restBallCount: coarseResult.restBallCount,
      rangeCount: coarseResult.denseRanges.length,
    );
    // 공이 사라진 구간만 전 프레임으로 다시 읽어 분석
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    final List<DenseRange> denseRanges = coarseResult.denseRanges;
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
              referencePixels: referencePixels!,
              soundTransients: soundTransients,
              hasAudio: audio != null,
              settings: settings,
              videoDurationSeconds: videoInfo.durationSeconds,
            ),
          ),
        ),
      );
    }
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
      coarseFrameCount: coarseFrameIndices.length,
    );
    return autoTrackResult;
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

  /// 후보가 확정이 아닌 이유: 타구음 하한 미달로 강등, 발사 미확인·낮은 점수로 후보
  String _describeDemotion(ImpactCandidate candidate) {
    final String? sanityDemotionReason =
        candidate.trajectorySanity?.demotionReason;
    if (sanityDemotionReason != null) {
      return 'demoted to possible (trajectory sanity: $sanityDemotionReason)';
    }
    final bool isDemotedBySound =
        candidate.kind == ImpactCandidateKind.ballLaunch &&
        candidate.confidence >= ImpactConfidenceScorer.autoAcceptConfidence &&
        candidate.hasAudio &&
        candidate.clickScore <
            ImpactConfidenceScorer.minimumConfirmedClickScore;
    return isDemotedBySound
        ? 'demoted to possible (click below minimum)'
        : 'possible';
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
      ' audio=${candidate.hasAudio}'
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
