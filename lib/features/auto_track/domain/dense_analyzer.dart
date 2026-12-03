import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis_settings.dart';
import 'ball_departure_finder.dart';
import 'ball_presence_meter.dart';
import 'camera_shift_estimator.dart';
import 'coarse_analyzer.dart';
import 'frame_blob_cache.dart';
import 'gray_frame.dart';
import 'impact_candidate.dart';
import 'impact_confidence_scorer.dart';
import 'impact_sound_finder.dart';
import 'launch_judge.dart';
import 'launch_tracer.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'rest_ball.dart';
import 'rest_object_judge.dart';
import 'screen_trajectory_builder.dart';

/// 촘촘한 탐색 입력: 한 구간의 전 프레임과 거친 탐색에서 넘어온 값
class DenseAnalysisInput {
  const DenseAnalysisInput({
    required this.denseFrames,
    required this.range,
    required this.referencePixels,
    required this.soundTransients,
    required this.hasMeaningfulSoundCandidate,
    required this.settings,
    required this.videoDurationSeconds,
  });

  final List<GrayFrame> denseFrames;
  final DenseRange range;
  final Uint8List referencePixels;
  final List<SoundTransient> soundTransients;
  final bool hasMeaningfulSoundCandidate;
  final AnalysisSettings settings;
  final double videoDurationSeconds;

  /// frameIndex(장면 컷) 앞까지만 남긴 입력: 영상이 거기서 끝난 것으로 봄
  DenseAnalysisInput endingBefore(int frameIndex) => DenseAnalysisInput(
    denseFrames: denseFrames.sublist(0, frameIndex),
    range: range,
    referencePixels: referencePixels,
    soundTransients: soundTransients,
    hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
    settings: settings,
    videoDurationSeconds: denseFrames[frameIndex].timeSeconds,
  );
}

/// 촘촘한 탐색: 흔들림 보정 > 임팩트 프레임 > 발사 궤적 > 속도 검사 > 타구음 대조 > 정지 물체 판정 > 신뢰도 > 궤적 초안 > 끝까지 추적
abstract final class DenseAnalyzer {
  // 정지 물체를 판정하는 시점: 임팩트보다 앞선 시간 (초, 클럽 헤드가 공에 닿기 전)
  static const double restObjectLeadSeconds = 0.5;

  /// 구간 프레임 흔들림 보정 > 판정용(구간 본래 끝까지)·추적용(전체) 묶음
  static DenseFrameSet prepareFrames(DenseAnalysisInput input) {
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
    // 판정은 구간 본래 끝까지만, 그 뒤 프레임은 끝까지 추적에만 씀
    final List<AlignedFrame> trackingAlignedFrames = alignedFrames;
    final int judgedFrameCount = math.min(
      input.range.lastFrameIndex - input.range.firstFrameIndex + 1,
      alignedFrames.length,
    );
    final List<AlignedFrame> judgedFrames = alignedFrames.sublist(
      0,
      judgedFrameCount,
    );
    final List<GrayFrame> stableFrames = <GrayFrame>[
      for (final AlignedFrame aligned in judgedFrames) aligned.frame,
    ];
    final FrameBlobCache blobCache = FrameBlobCache(stableFrames);
    return (
      judged: judgedFrames,
      tracking: trackingAlignedFrames,
      blobCache: blobCache,
    );
  }

  static List<ImpactCandidate> analyze(DenseAnalysisInput input) {
    final AnalysisSettings settings = input.settings;
    final DenseFrameSet frameSet = prepareFrames(input);
    final List<GrayFrame> stableFrames = <GrayFrame>[
      for (final AlignedFrame aligned in frameSet.judged) aligned.frame,
    ];
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final CoarseDeparture coarseDeparture in input.range.departures) {
      final RestBall restBall = coarseDeparture.restBall;
      final BallPresenceSeries? series = BallPresenceMeter.measure(
        stableFrames,
        restBall,
        maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
      );
      if (series == null) continue;
      final DenseDeparture? departure = BallDepartureFinder.findDense(
        series: series,
        coarseDeparture: coarseDeparture,
        settings: settings,
      );
      if (departure == null) continue;
      final ImpactCandidate candidate = buildCandidate(
        input,
        frameSet,
        restBall,
        departure,
      );
      // 약한 근거의 정지 공은 발사 궤적까지 있어야 후보
      if (!restBall.isWeaklySupported ||
          candidate.kind == ImpactCandidateKind.ballLaunch) {
        candidates.add(candidate);
      }
    }
    return candidates;
  }

  /// 후보 1건: 발사 궤적·화면 좌표 > 타구음 > 속도·방향 검사 > 궤적 초안·끝까지 추적 > 정지 물체 판정
  static ImpactCandidate buildCandidate(
    DenseAnalysisInput input,
    DenseFrameSet frameSet,
    RestBall restBall,
    DenseDeparture departure, {
    bool isVerifiedBall = false,
  }) {
    final List<AlignedFrame> alignedFrames = frameSet.judged;
    final AnalysisSettings settings = input.settings;
    final int impactIndex = departure.impactIndex;
    final (:track, :motion, :screenPoints) = LaunchTracer.trace(
      settings,
      alignedFrames,
      frameSet.blobCache,
      restBall,
      impactIndex,
      isVerifiedBall: isVerifiedBall,
    );
    final double impactTime = alignedFrames[impactIndex].frame.timeSeconds;
    final double clickScore = _findClickScore(input, impactTime);
    final LaunchJudgement launch = LaunchJudge.judge(
      motion,
      track,
      restBall,
      departure.isAbrupt,
      settings,
      screenPoints,
      isVerifiedBall: isVerifiedBall,
    );
    final ScreenTrajectory trajectory = _buildTrajectory(
      input,
      frameSet,
      restBall,
      impactIndex,
      track,
      screenPoints,
      motion,
      launch,
    );
    final RestObjectJudgement restObject = _judgeRestObject(
      alignedFrames,
      restBall,
      impactIndex,
      settings,
    );
    return ImpactCandidate(
      timeSeconds: impactTime,
      confidence: _scoreConfidence(departure, launch, clickScore, restObject),
      restObject: restObject,
      kind: launch.isLaunch
          ? ImpactCandidateKind.ballLaunch
          : ImpactCandidateKind.ballMoved,
      ballX: trajectory.ballPoint.x,
      ballY: trajectory.ballPoint.y,
      trackPoints: trajectory.trackPoints,
      draftPoints: trajectory.draftPoints,
      isSlowMotionSuspected: launch.isLaunch && launch.judgement.isSuspected,
      hasMeaningfulSoundCandidate: input.hasMeaningfulSoundCandidate,
      clickScore: clickScore,
      screenSpeedDiametersPerSecond: LaunchTracer.measureScreenSpeedDiameters(
        alignedFrames,
        track,
        restBall,
      ),
      launchSpeedMetersPerSecond: motion?.speedMetersPerSecond,
      launchElevationDegrees: launch.condition?.elevationDegrees,
      backspinRpm: launch.condition?.backspinRpm,
      clubCategory: launch.condition?.clubCategory,
      trajectorySanity: trajectory.sanity,
      launchRejectionReason: launch.rejectionReason,
      flightTrace: trajectory.trackedFlight?.trace,
      isWeakRestBall: restBall.isWeaklySupported,
      shotShape: trajectory.shotShape,
    );
  }

  /// 임팩트 전 공이 놓여 있던 프레임에서 정지 물체 판정 (구간이 짧으면 첫 프레임)
  static RestObjectJudgement _judgeRestObject(
    List<AlignedFrame> alignedFrames,
    RestBall restBall,
    int impactIndex,
    AnalysisSettings settings,
  ) {
    final int leadFrames = (restObjectLeadSeconds * settings.framesPerSecond)
        .round();
    return RestObjectJudge.judge(
      alignedFrames[math.max(impactIndex - leadFrames, 0)].frame,
      restBall,
    );
  }

  /// 영상·타구음 점수 > 공이 아닌 정지 물체는 상한 적용
  static double _scoreConfidence(
    DenseDeparture departure,
    LaunchJudgement launch,
    double clickScore,
    RestObjectJudgement restObject,
  ) => ImpactConfidenceScorer.capForRestObject(
    confidence: ImpactConfidenceScorer.scoreCandidate(
      isAbrupt: departure.isAbrupt,
      trackScore: launch.trackScore,
      clickScore: clickScore,
      isSlowMotionSuspected: launch.isLaunch && launch.judgement.isSuspected,
    ),
    isLaunch: launch.isLaunch,
    clickScore: clickScore,
    restObject: restObject,
  );

  /// 화면 비율 좌표 궤적 조립 (차분 문턱은 판정 구간 기준 그대로)
  static ScreenTrajectory _buildTrajectory(
    DenseAnalysisInput input,
    DenseFrameSet frameSet,
    RestBall restBall,
    int impactIndex,
    List<LaunchTrackPoint> track,
    ScreenObservedPoints screenPoints,
    LaunchMotion? motion,
    LaunchJudgement launch,
  ) => ScreenTrajectoryBuilder.build(
    judgedFrames: frameSet.judged,
    trackingFrames: frameSet.tracking,
    noiseThreshold: frameSet.blobCache.estimateThreshold(
      math.max(impactIndex, 1) - 1,
    ),
    settings: input.settings,
    videoDurationSeconds: input.videoDurationSeconds,
    restBall: restBall,
    impactIndex: impactIndex,
    observedPoints: screenPoints,
    track: track,
    motion: motion,
    condition: launch.condition,
    timeScale: launch.judgement.timeScale ?? 1,
  );

  /// 타구음 대조: 허용 오차 안에서 가장 타구음다운 소리의 점수 (없으면 0)
  static double _findClickScore(DenseAnalysisInput input, double impactTime) {
    double clickScore = 0;
    for (final SoundTransient transient in input.soundTransients) {
      final double soundDelay = transient.timeSeconds - impactTime;
      if (soundDelay >=
              -AnalysisSettings.soundLeadToleranceSeconds -
                  input.settings.frameSeconds &&
          soundDelay <= AnalysisSettings.soundLagToleranceSeconds) {
        clickScore = math.max(clickScore, transient.clickScore);
      }
    }
    return clickScore;
  }
}

/// 구간 프레임 묶음: 판정용(구간 본래 끝까지), 추적용(뒤쪽 포함 전체), 판정용 프레임의 움직임 계산 보관
typedef DenseFrameSet = ({
  List<AlignedFrame> judged,
  List<AlignedFrame> tracking,
  FrameBlobCache blobCache,
});
