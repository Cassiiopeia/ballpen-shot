import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/coarse_scan_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/dense_range_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/foot_region_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/dense_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/picked_impact_times.dart';

/// 규칙 방식 판정: 발밑 영역 원본 해상도 > 타구가 없으면 솎아 읽으며 정지 공 탐색 > 사라진 구간만 전 프레임 분석
abstract final class RuleAnalysisStage {
  // 진행률 중 거친 탐색 마무리까지의 끝 (나머지는 구간 분석)
  static const double coarseFinishProgressEnd = 0.75;

  /// 규칙 방식: 발밑 영역 판정, 타구가 없으면 저해상도 전체 탐색으로 대체
  /// 고른 타격 순간: 발밑 영역을 읽는 소스는 그 창 결과가 전부, 못 읽는 소스는 전체 탐색 뒤 고른 시각 앞뒤만
  static Future<List<ImpactCandidate>> analyze({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration? pickedImpactTime,
    required Duration chunkTimeout,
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
      chunkTimeout: chunkTimeout,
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

  /// 저해상도 전체 탐색: 솎아 읽기 > 거친 탐색 마무리 > 구간 분석
  static Future<List<ImpactCandidate>> _analyzeWholeFrames({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration chunkTimeout,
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
      chunkTimeout: chunkTimeout,
    );
    AutoTrackResultLogger.logWholeFrameScan(
      restBallCount: coarseResult.restBallCount,
      denseRangeCount: coarseResult.denseRanges.length,
      coarseFrameCount: coarseScan.frameIndices.length,
    );
    return candidates;
  }

  /// 공이 사라진 구간만 전 프레임으로 다시 읽어 분석
  static Future<List<ImpactCandidate>> _analyzeDenseRanges({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required CoarseScan coarseScan,
    required List<DenseRange> denseRanges,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration chunkTimeout,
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
