import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis_settings.dart';
import 'ball_departure_finder.dart';
import 'ball_presence_meter.dart';
import 'camera_shift_estimator.dart';
import 'coarse_analyzer.dart';
import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'impact_candidate.dart';
import 'impact_confidence_scorer.dart';
import 'impact_sound_finder.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'moving_blob_detector.dart';
import 'rest_ball.dart';
import 'slow_motion_judge.dart';
import 'trajectory_draft_builder.dart';
import 'trajectory_sanity_checker.dart';

/// 촘촘한 탐색 입력: 한 구간의 전 프레임과 거친 탐색에서 넘어온 값
class DenseAnalysisInput {
  const DenseAnalysisInput({
    required this.denseFrames,
    required this.range,
    required this.referencePixels,
    required this.soundTransients,
    required this.hasAudio,
    required this.settings,
    required this.videoDurationSeconds,
  });

  final List<GrayFrame> denseFrames;
  final DenseRange range;
  final Uint8List referencePixels;
  final List<SoundTransient> soundTransients;
  final bool hasAudio;
  final AnalysisSettings settings;
  final double videoDurationSeconds;
}

/// 촘촘한 탐색: 흔들림 보정 > 임팩트 프레임 > 발사 궤적 > 속도 검사 > 타구음 대조 > 신뢰도 > 궤적 초안
abstract final class DenseAnalyzer {
  static List<ImpactCandidate> analyze(DenseAnalysisInput input) {
    final AnalysisSettings settings = input.settings;
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    int shiftX = input.range.startShiftX, shiftY = input.range.startShiftY;
    for (final GrayFrame frame in input.denseFrames) {
      final AlignedFrame aligned = CameraShiftEstimator.align(
        frame: frame,
        referencePixels: input.referencePixels,
        startShiftX: shiftX,
        startShiftY: shiftY,
      );
      shiftX = aligned.shiftX;
      shiftY = aligned.shiftY;
      alignedFrames.add(aligned);
    }
    final List<GrayFrame> stableFrames = <GrayFrame>[
      for (final AlignedFrame aligned in alignedFrames) aligned.frame,
    ];
    final _BlobCache blobCache = _BlobCache(stableFrames);
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final CoarseDeparture coarseDeparture in input.range.departures) {
      final RestBall restBall = coarseDeparture.restBall;
      final BallPresenceSeries? series = BallPresenceMeter.measure(
        stableFrames,
        restBall,
      );
      if (series == null) continue;
      final DenseDeparture? departure = BallDepartureFinder.findDense(
        series: series,
        coarseDeparture: coarseDeparture,
        settings: settings,
      );
      if (departure == null) continue;
      candidates.add(
        _buildCandidate(input, alignedFrames, blobCache, restBall, departure),
      );
    }
    return candidates;
  }

  static ImpactCandidate _buildCandidate(
    DenseAnalysisInput input,
    List<AlignedFrame> alignedFrames,
    _BlobCache blobCache,
    RestBall restBall,
    DenseDeparture departure,
  ) {
    final AnalysisSettings settings = input.settings;
    final int impactIndex = departure.impactIndex;
    final GrayFrame impactFrame = alignedFrames[impactIndex].frame;
    final int frameWidth = impactFrame.width;
    final int frameHeight = impactFrame.height;
    // 발사 궤적 (임팩트 프레임부터 탐색 창만큼)
    final int firstBlobIndex = math.max(impactIndex, 1);
    final int lastBlobIndex = math.min(
      impactIndex + settings.trackWindowFrames,
      alignedFrames.length - 2,
    );
    final double threshold = blobCache.estimateThreshold(firstBlobIndex - 1);
    final Map<int, List<MovingBlob>> blobsByFrame = <int, List<MovingBlob>>{
      for (
        int frameIndex = firstBlobIndex;
        frameIndex <= lastBlobIndex;
        frameIndex++
      )
        frameIndex: blobCache.detect(frameIndex, threshold),
    };
    final List<LaunchTrackPoint> track = LaunchTrackLinker.link(
      blobsByFrame: blobsByFrame,
      anchorX: restBall.centerX,
      anchorY: restBall.centerY,
      diameter: restBall.diameter,
      impactFrameIndex: impactIndex,
      settings: settings,
    );
    double toTimeSeconds(int frameIndex) =>
        alignedFrames[frameIndex].frame.timeSeconds;
    final LaunchMotion? motion = LaunchMotionFitter.fit(
      track: track,
      toTimeSeconds: toTimeSeconds,
      impactFrameIndex: impactIndex,
      restBall: restBall,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      frameSeconds: settings.frameSeconds,
    );
    final double screenSpeed =
        _measureScreenSpeed(track, toTimeSeconds) / restBall.diameter;
    // 타구음 대조 (허용 오차 안에서 가장 타구음다운 소리)
    final double impactTime = impactFrame.timeSeconds;
    double clickScore = 0;
    for (final SoundTransient transient in input.soundTransients) {
      final double soundDelay = transient.timeSeconds - impactTime;
      if (soundDelay >=
              -AnalysisSettings.soundLeadToleranceSeconds -
                  settings.frameSeconds &&
          soundDelay <= AnalysisSettings.soundLagToleranceSeconds) {
        clickScore = math.max(clickScore, transient.clickScore);
      }
    }
    // 속도 검사: 실시간 샷 속도이거나 슬로모션 배율로 설명되는 속도여야 발사로 인정
    final SlowMotionJudgement judgement = motion == null
        ? (timeScale: null, isSuspected: false)
        : SlowMotionJudge.judge(motion.speedMetersPerSecond);
    final double? timeScale = judgement.timeScale;
    final double trackScore = ImpactConfidenceScorer.scoreTrack(
      trackPointCount: track.length,
      isAbrupt: departure.isAbrupt,
      isFastEnough: timeScale != null,
      settings: settings,
    );
    final bool isLaunch = trackScore > 0;
    final LaunchCondition? condition = isLaunch && motion != null
        ? LaunchConditionEstimator.estimate(
            observedVelocity: motion.velocity,
            trackPointCount: track.length,
            timeScale: timeScale!,
          )
        : null;
    TimedScreenPoint toScreenPoint(
      double centerX,
      double centerY,
      int frameIndex,
    ) => (
      timeSeconds: toTimeSeconds(frameIndex),
      x: (centerX + alignedFrames[frameIndex].shiftX) / frameWidth,
      y: (centerY + alignedFrames[frameIndex].shiftY) / frameHeight,
    );
    final TimedScreenPoint ballPoint = toScreenPoint(
      restBall.centerX,
      restBall.centerY,
      impactIndex,
    );
    final List<TimedScreenPoint> trackPoints = <TimedScreenPoint>[
      for (final LaunchTrackPoint point in track)
        toScreenPoint(point.centerX, point.centerY, point.frameIndex),
    ];
    final TrajectorySanityReport? trajectorySanity = condition != null
        ? TrajectoryDraftBuilder.buildWithSanity(
            motion: motion!,
            condition: condition,
            ballPoint: ballPoint,
            trackPoints: trackPoints,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            videoDurationSeconds: input.videoDurationSeconds,
            frameSeconds: settings.frameSeconds,
            ballDiameterPixels: restBall.diameter,
            timeScale: timeScale!,
          )
        : null;
    final List<TimedScreenPoint> draftPoints =
        trajectorySanity?.points ?? const <TimedScreenPoint>[];
    return ImpactCandidate(
      timeSeconds: impactTime,
      confidence: ImpactConfidenceScorer.scoreCandidate(
        hasAudio: input.hasAudio,
        isAbrupt: departure.isAbrupt,
        trackScore: trackScore,
        clickScore: clickScore,
        isSlowMotionSuspected: isLaunch && judgement.isSuspected,
      ),
      kind: isLaunch
          ? ImpactCandidateKind.ballLaunch
          : ImpactCandidateKind.ballMoved,
      ballX: ballPoint.x,
      ballY: ballPoint.y,
      trackPoints: trackPoints,
      draftPoints: draftPoints,
      isSlowMotionSuspected: isLaunch && judgement.isSuspected,
      hasAudio: input.hasAudio,
      clickScore: clickScore,
      screenSpeedDiametersPerSecond: screenSpeed,
      launchSpeedMetersPerSecond: motion?.speedMetersPerSecond,
      launchElevationDegrees: condition?.elevationDegrees,
      backspinRpm: condition?.backspinRpm,
      clubCategory: condition?.clubCategory,
      trajectorySanity: trajectorySanity,
    );
  }

  /// 궤적 초반 화면 속도(픽셀/초): 첫 점에서 최소 점 수 번째 점까지 이동 거리 / 걸린 시간
  static double _measureScreenSpeed(
    List<LaunchTrackPoint> track,
    double Function(int frameIndex) toTimeSeconds,
  ) {
    if (track.length < 2) return 0;
    final LaunchTrackPoint firstPoint = track.first;
    final LaunchTrackPoint speedPoint =
        track[math.min(track.length, AnalysisSettings.minimumTrackPointCount) -
            1];
    return (speedPoint.alongDistance - firstPoint.alongDistance) /
        (toTimeSeconds(speedPoint.frameIndex) -
            toTimeSeconds(firstPoint.frameIndex));
  }
}

/// 프레임별 3x3 흐림과 움직이는 물체 계산을 한 번만 하도록 보관
class _BlobCache {
  _BlobCache(this._frames);

  final List<GrayFrame> _frames;
  final Map<int, Uint8List> _blurredByFrame = <int, Uint8List>{};
  final Map<int, List<MovingBlob>> _blobsByFrame = <int, List<MovingBlob>>{};
  double? _cachedThreshold;

  Uint8List _blurred(int frameIndex) =>
      _blurredByFrame.putIfAbsent(frameIndex, () {
        final GrayFrame frame = _frames[frameIndex];
        return GrayImageOperations.blurThreeByThree(
          frame.pixels,
          frame.width,
          frame.height,
        );
      });

  /// 구간에서 처음 요청된 프레임 쌍의 노이즈로 차이 문턱 결정
  double estimateThreshold(int frameIndex) =>
      _cachedThreshold ??= MovingBlobDetector.estimateThreshold(
        _blurred(frameIndex),
        _blurred(frameIndex + 1),
      );

  List<MovingBlob> detect(int frameIndex, double threshold) =>
      _blobsByFrame.putIfAbsent(frameIndex, () {
        final GrayFrame frame = _frames[frameIndex];
        return MovingBlobDetector.detect(
          previousBlurred: _blurred(frameIndex - 1),
          currentBlurred: _blurred(frameIndex),
          nextBlurred: _blurred(frameIndex + 1),
          width: frame.width,
          height: frame.height,
          threshold: threshold,
        );
      });
}
