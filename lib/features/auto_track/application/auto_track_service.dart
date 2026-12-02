import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_candidate_mapper.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/dense_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

/// 분석 취소 신호: cancel 뒤 다음 단계 경계에서 중단
class AutoTrackCancellation {
  bool isCancelled = false;

  void cancel() => isCancelled = true;
}

/// 취소로 분석이 중단됨
class AutoTrackCancelledException implements Exception {
  const AutoTrackCancelledException();
}

/// 자동 감지 실행: 솎아 읽기 > 거친 탐색(isolate) > 필요한 구간만 전 프레임 > 촘촘한 탐색(isolate) > 판정
class AutoTrackService {
  const AutoTrackService();

  // 한 번에 읽는 프레임 수 (진행률 갱신과 취소 확인 단위)
  static const int frameReadChunkSize = 16;
  // 후보 제시에 그림을 붙이는 최대 후보 수
  static const int maximumReviewCandidateCount = 3;
  // 진행률 구간 끝: 솎아 읽기, 오디오, 거친 탐색, 촘촘한 탐색
  static const double coarseReadProgressEnd = 0.55;
  static const double audioProgressEnd = 0.65;
  static const double coarseAnalysisProgressEnd = 0.75;
  static const double denseProgressEnd = 0.97;

  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackCancellation cancellation,
    required ValueChanged<double> onProgress,
  }) async {
    final Stopwatch totalWatch = Stopwatch()..start();
    final Map<String, int> stageMilliseconds = <String, int>{};
    Future<T> timeStage<T>(String stageName, Future<T> Function() run) async {
      _throwIfCancelled(cancellation);
      final Stopwatch stageWatch = Stopwatch()..start();
      final T stageResult = await run();
      stageMilliseconds[stageName] =
          (stageMilliseconds[stageName] ?? 0) + stageWatch.elapsedMilliseconds;
      return stageResult;
    }

    final SwingVideoInfo videoInfo = await timeStage(
      'info',
      frameSource.readVideoInfo,
    );
    final AnalysisSettings settings = AnalysisSettings.fromVideo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
    );
    // 0단계: 일정 간격으로 솎아 읽기
    final List<GrayFrame> coarseFrames = await timeStage(
      'coarseRead',
      () => _readFramesInChunks(
        frameSource: frameSource,
        frameIndices: CoarseAnalyzer.listCoarseFrameIndices(
          settings: settings,
          totalFrameCount: videoInfo.totalFrameCount,
        ),
        videoInfo: videoInfo,
        cancellation: cancellation,
        onChunkProgress: (double share) =>
            onProgress(coarseReadProgressEnd * share),
      ),
    );
    if (coarseFrames.isEmpty) {
      return _buildResult(
        const <ImpactCandidate>[],
        videoInfo,
        stageMilliseconds,
        frameSource,
      );
    }
    final AudioSamples? audio = await timeStage(
      'audio',
      audioSource.readAudioSamples,
    );
    onProgress(audioProgressEnd);
    final CoarseAnalysisResult coarseResult = await timeStage(
      'coarseAnalysis',
      () => compute(
        CoarseAnalyzer.analyze,
        CoarseAnalysisInput(
          coarseFrames: coarseFrames,
          audio: audio,
          settings: settings,
          totalFrameCount: videoInfo.totalFrameCount,
        ),
      ),
    );
    onProgress(coarseAnalysisProgressEnd);
    // 공이 사라진 구간만 전 프레임으로 다시 읽어 분석
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final (int rangeIndex, DenseRange range)
        in coarseResult.denseRanges.indexed) {
      final List<GrayFrame> denseFrames = await timeStage(
        'denseRead',
        () => _readFramesInChunks(
          frameSource: frameSource,
          frameIndices: <int>[
            for (
              int frameIndex = range.firstFrameIndex;
              frameIndex <= range.lastFrameIndex;
              frameIndex++
            )
              frameIndex,
          ],
          videoInfo: videoInfo,
          cancellation: cancellation,
          onChunkProgress: (_) {},
        ),
      );
      candidates.addAll(
        await timeStage(
          'denseAnalysis',
          () => compute(
            DenseAnalyzer.analyze,
            DenseAnalysisInput(
              denseFrames: denseFrames,
              range: range,
              referencePixels: coarseResult.referencePixels,
              soundTransients: coarseResult.soundTransients,
              hasAudio: audio != null,
              settings: settings,
              videoDurationSeconds: videoInfo.durationSeconds,
            ),
          ),
        ),
      );
      onProgress(
        coarseAnalysisProgressEnd +
            (denseProgressEnd - coarseAnalysisProgressEnd) *
                (rangeIndex + 1) /
                coarseResult.denseRanges.length,
      );
    }
    candidates.addAll(
      _listAudioOnlyCandidates(
        coarseResult.soundTransients,
        candidates,
        settings,
      ),
    );
    _throwIfCancelled(cancellation);
    final AutoTrackResult result = await _buildResult(
      candidates,
      videoInfo,
      stageMilliseconds,
      frameSource,
    );
    stageMilliseconds['total'] = totalWatch.elapsedMilliseconds;
    onProgress(1);
    _logResult(result);
    return result;
  }

  Future<List<GrayFrame>> _readFramesInChunks({
    required SwingFrameSource frameSource,
    required List<int> frameIndices,
    required SwingVideoInfo videoInfo,
    required AutoTrackCancellation cancellation,
    required ValueChanged<double> onChunkProgress,
  }) async {
    final List<GrayFrame> frames = <GrayFrame>[];
    for (
      int chunkStart = 0;
      chunkStart < frameIndices.length;
      chunkStart += frameReadChunkSize
    ) {
      _throwIfCancelled(cancellation);
      final int chunkEnd = chunkStart + frameReadChunkSize < frameIndices.length
          ? chunkStart + frameReadChunkSize
          : frameIndices.length;
      frames.addAll(
        await frameSource.readGrayFrames(
          frameIndices.sublist(chunkStart, chunkEnd),
          videoInfo,
        ),
      );
      onChunkProgress(chunkEnd / frameIndices.length);
    }
    return frames;
  }

  /// 영상 근거 없는 또렷한 소리 > 수동 선택용 낮은 신뢰도 후보
  List<ImpactCandidate> _listAudioOnlyCandidates(
    List<SoundTransient> soundTransients,
    List<ImpactCandidate> videoCandidates,
    AnalysisSettings settings,
  ) {
    return <ImpactCandidate>[
      for (final SoundTransient transient in soundTransients)
        if (transient.clickScore >
                ImpactConfidenceScorer.minimumAudioOnlyClickScore &&
            !videoCandidates.any(
              (ImpactCandidate candidate) =>
                  (candidate.timeSeconds - transient.timeSeconds).abs() <=
                  settings.audioMatchSeconds + settings.frameSeconds,
            ))
          ImpactCandidate(
            timeSeconds: transient.timeSeconds,
            confidence:
                ImpactConfidenceScorer.audioOnlyWeight * transient.clickScore,
            kind: ImpactCandidateKind.audioOnly,
            clickScore: transient.clickScore,
          ),
    ];
  }

  /// 후보 정렬·판정 > 화면용 후보, 후보 제시일 때만 장면 그림을 붙임
  Future<AutoTrackResult> _buildResult(
    List<ImpactCandidate> candidates,
    SwingVideoInfo videoInfo,
    Map<String, int> stageMilliseconds,
    SwingFrameSource frameSource,
  ) async {
    final List<ImpactCandidate> ranked = ImpactConfidenceScorer.rankCandidates(
      candidates,
    );
    final ImpactDecision decision = ImpactConfidenceScorer.decide(ranked);
    final Duration videoDuration = Duration(
      microseconds: (videoInfo.durationSeconds * Duration.microsecondsPerSecond)
          .round(),
    );
    final List<AutoTrackCandidate> mapped = <AutoTrackCandidate>[
      for (final ImpactCandidate candidate in ranked)
        AutoTrackCandidateMapper.toCandidate(candidate, videoDuration),
    ];
    if (decision == ImpactDecision.review) {
      final Stopwatch previewWatch = Stopwatch()..start();
      for (
        int candidateIndex = 0;
        candidateIndex < mapped.length &&
            candidateIndex < maximumReviewCandidateCount;
        candidateIndex++
      ) {
        mapped[candidateIndex] = mapped[candidateIndex].withPreviewImage(
          await frameSource.readPreviewImage(
            ranked[candidateIndex].timeSeconds,
          ),
        );
      }
      stageMilliseconds['preview'] = previewWatch.elapsedMilliseconds;
    }
    return AutoTrackResult(
      decision: decision,
      candidates: mapped,
      framesPerSecond: videoInfo.framesPerSecond,
      stageMilliseconds: stageMilliseconds,
    );
  }

  void _throwIfCancelled(AutoTrackCancellation cancellation) {
    if (cancellation.isCancelled) throw const AutoTrackCancelledException();
  }

  /// 디버그 빌드에서만 결과 한 줄 + 단계별 소요 시간 한 줄
  void _logResult(AutoTrackResult result) {
    if (!kDebugMode) return;
    final AutoTrackCandidate? best = result.bestCandidate;
    debugPrint(
      '[auto track] decision=${result.decision.name}'
      ' impact=${best == null ? 'none' : '${(best.impactTime.inMilliseconds / 1000).toStringAsFixed(3)}s'}'
      ' confidence=${(best?.confidence ?? 0).toStringAsFixed(2)}'
      ' kind=${best?.kind.name ?? 'none'}'
      ' trackPoints=${best?.launchPoints.length ?? 0}'
      ' points=${best?.points.length ?? 0}'
      ' draft=${best?.hasTrajectoryDraft ?? false}'
      ' click=${(best?.clickScore ?? 0).toStringAsFixed(2)}'
      ' screenSpeed=${(best?.screenSpeedDiametersPerSecond ?? 0).round()}d/s'
      ' launchSpeed=${best?.launchSpeedMetersPerSecond?.toStringAsFixed(1) ?? 'none'}m/s'
      ' slowMotion=${best?.isSlowMotionSuspected ?? false}'
      ' candidates=${result.candidates.length}'
      ' fps=${result.framesPerSecond.toStringAsFixed(1)}',
    );
    debugPrint(
      '[auto track] stage ms : ${result.stageMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}=${stage.value}').join(' ')}',
    );
  }
}
