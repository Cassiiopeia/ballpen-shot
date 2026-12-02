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
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'moving_blob_detector.dart';
import 'rest_ball.dart';
import 'rest_object_evidence.dart';
import 'slow_motion_judge.dart';
import 'tracked_flight_extender.dart';
import 'trajectory_draft_builder.dart';
import 'trajectory_sanity_checker.dart';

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
}

/// 촘촘한 탐색: 흔들림 보정 > 임팩트 프레임 > 발사 궤적 > 속도 검사 > 타구음 대조 > 신뢰도 > 궤적 초안 > 끝까지 추적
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
    final _FrameSet frameSet = (
      judged: judgedFrames,
      tracking: trackingAlignedFrames,
      blobCache: blobCache,
    );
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
      candidates.add(_buildCandidate(input, frameSet, restBall, departure));
    }
    return candidates;
  }

  static ImpactCandidate _buildCandidate(
    DenseAnalysisInput input,
    _FrameSet frameSet,
    RestBall restBall,
    DenseDeparture departure,
  ) {
    final List<AlignedFrame> alignedFrames = frameSet.judged;
    final AnalysisSettings settings = input.settings;
    final int impactIndex = departure.impactIndex;
    final List<LaunchTrackPoint> track = _linkLaunchTrack(
      settings,
      alignedFrames,
      frameSet.blobCache,
      restBall,
      impactIndex,
    );
    final LaunchMotion? motion = _fitMotion(
      settings,
      alignedFrames,
      restBall,
      impactIndex,
      track,
    );
    final double impactTime = alignedFrames[impactIndex].frame.timeSeconds;
    final double clickScore = _findClickScore(
      input.soundTransients,
      impactTime,
      settings.frameSeconds,
    );
    final _LaunchJudgement launch = _judgeLaunch(
      motion,
      track,
      restBall,
      departure.isAbrupt,
      settings,
    );
    final _ScreenTrajectory trajectory = _buildScreenTrajectory(
      input,
      frameSet,
      restBall,
      impactIndex,
      track,
      motion,
      launch,
    );
    return ImpactCandidate(
      timeSeconds: impactTime,
      confidence: ImpactConfidenceScorer.scoreCandidate(
        isAbrupt: departure.isAbrupt,
        trackScore: launch.trackScore,
        clickScore: clickScore,
        isSlowMotionSuspected: launch.isLaunch && launch.judgement.isSuspected,
      ),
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
      screenSpeedDiametersPerSecond: _measureScreenSpeedDiameters(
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
    );
  }

  /// 발사 운동 맞춤 (점 2개 미만이거나 맞출 수 없으면 null)
  static LaunchMotion? _fitMotion(
    AnalysisSettings settings,
    List<AlignedFrame> alignedFrames,
    RestBall restBall,
    int impactIndex,
    List<LaunchTrackPoint> track,
  ) {
    final GrayFrame impactFrame = alignedFrames[impactIndex].frame;
    return LaunchMotionFitter.fit(
      track: track,
      toTimeSeconds: (int frameIndex) =>
          alignedFrames[frameIndex].frame.timeSeconds,
      impactFrameIndex: impactIndex,
      restBall: restBall,
      frameWidth: impactFrame.width,
      frameHeight: impactFrame.height,
      frameSeconds: settings.frameSeconds,
    );
  }

  /// 속도 검사: 실시간 샷 속도이거나 슬로모션 배율로 설명되는 속도여야 발사로 인정 > 발사면 조건 추정
  static _LaunchJudgement _judgeLaunch(
    LaunchMotion? motion,
    List<LaunchTrackPoint> track,
    RestBall restBall,
    bool isAbrupt,
    AnalysisSettings settings,
  ) {
    final int trackPointCount = track.length;
    final SlowMotionJudgement judgement = motion == null
        ? (timeScale: null, isSuspected: false)
        : SlowMotionJudge.judge(motion.speedMetersPerSecond);
    final double? timeScale = judgement.timeScale;
    // 첫 덩어리가 공 크기가 아니면 정지 물체가 공이 아님 (신발·장갑·구름 가장자리)
    final bool isBallSized = RestObjectEvidence.isFirstBlobBallSized(
      track,
      restBall,
    );
    final double trackScore = ImpactConfidenceScorer.scoreTrack(
      trackPointCount: trackPointCount,
      isAbrupt: isAbrupt,
      isFastEnough: timeScale != null && isBallSized,
      settings: settings,
    );
    final String? rejectionReason =
        trackPointCount >= AnalysisSettings.minimumTrackPointCount &&
            !isBallSized
        ? 'first blob ${RestObjectEvidence.measureFirstBlobAreaRatio(track, restBall).toStringAsFixed(2)}x of rest object area'
              ' (min ${RestObjectEvidence.minimumFirstBlobAreaRatio})'
        : null;
    final bool isLaunch = trackScore > 0;
    final LaunchCondition? condition = isLaunch && motion != null
        ? LaunchConditionEstimator.estimate(
            observedVelocity: motion.velocity,
            trackPointCount: trackPointCount,
            timeScale: timeScale!,
          )
        : null;
    return _LaunchJudgement(
      judgement: judgement,
      trackScore: trackScore,
      isLaunch: isLaunch,
      condition: condition,
      rejectionReason: rejectionReason,
    );
  }

  /// 공·궤적 점을 화면 비율 좌표로 > 발사 조건이 있으면 궤적 초안 + 건전성 검사 > 끝까지 추적해 초안 다시 맞춤
  static _ScreenTrajectory _buildScreenTrajectory(
    DenseAnalysisInput input,
    _FrameSet frameSet,
    RestBall restBall,
    int impactIndex,
    List<LaunchTrackPoint> track,
    LaunchMotion? motion,
    _LaunchJudgement launch,
  ) {
    final List<AlignedFrame> alignedFrames = frameSet.judged;
    final GrayFrame impactFrame = alignedFrames[impactIndex].frame;
    final int frameWidth = impactFrame.width;
    final int frameHeight = impactFrame.height;
    TimedScreenPoint toScreenPoint(
      double centerX,
      double centerY,
      int frameIndex,
    ) => _toScreenPoint(
      alignedFrames,
      frameWidth,
      frameHeight,
      centerX,
      centerY,
      frameIndex,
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
    final LaunchCondition? condition = launch.condition;
    final TrajectorySanityReport? sanity = condition != null
        ? TrajectoryDraftBuilder.buildWithSanity(
            motion: motion!,
            condition: condition,
            ballPoint: ballPoint,
            trackPoints: trackPoints,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            videoDurationSeconds: input.videoDurationSeconds,
            frameSeconds: input.settings.frameSeconds,
            ballDiameterPixels: restBall.diameter,
            timeScale: launch.judgement.timeScale!,
          )
        : null;
    // 초안이 검사를 통과한 발사만 초안을 다시 맞춤 (판정·점수는 처음 연결 점 기준 그대로)
    final bool canExtendDraft = sanity != null && !sanity.isDemoted;
    final TrackedFlight? trackedFlight = _followFlight(
      input: input,
      frameSet: frameSet,
      restBall: restBall,
      impactIndex: impactIndex,
      track: track,
      motion: canExtendDraft ? motion : null,
      condition: canExtendDraft ? condition : null,
      ballPoint: ballPoint,
      timeScale: launch.judgement.timeScale ?? 1,
    );
    return (
      ballPoint: ballPoint,
      trackPoints: trackPoints,
      sanity: sanity,
      draftPoints:
          trackedFlight?.extendedDraftPoints ??
          sanity?.points ??
          const <TimedScreenPoint>[],
      trackedFlight: trackedFlight,
    );
  }

  /// 발사 뒤 끝까지 추적: 추적용 전체 프레임에서 예측 창 탐색 > 추적 점에 초안 재맞춤
  static TrackedFlight? _followFlight({
    required DenseAnalysisInput input,
    required _FrameSet frameSet,
    required RestBall restBall,
    required int impactIndex,
    required List<LaunchTrackPoint> track,
    required LaunchMotion? motion,
    required LaunchCondition? condition,
    required TimedScreenPoint ballPoint,
    required double timeScale,
  }) {
    final List<AlignedFrame> trackingFrames = frameSet.tracking;
    return TrackedFlightExtender.follow(
      stableFrames: <GrayFrame>[
        for (final AlignedFrame aligned in trackingFrames) aligned.frame,
      ],
      linkedTrack: track,
      noiseThreshold: frameSet.blobCache.estimateThreshold(
        math.max(impactIndex, 1) - 1,
      ),
      settings: input.settings,
      toScreenPoint: (double centerX, double centerY, int frameIndex) =>
          _toScreenPoint(
            trackingFrames,
            trackingFrames.first.frame.width,
            trackingFrames.first.frame.height,
            centerX,
            centerY,
            frameIndex,
          ),
      motion: motion,
      condition: condition,
      ballPoint: ballPoint,
      ballDiameterPixels: restBall.diameter,
      videoDurationSeconds: input.videoDurationSeconds,
      timeScale: timeScale,
    );
  }

  /// 발사 궤적 연결: 임팩트 프레임부터 탐색 창만큼 움직이는 물체 검출 > 궤적 연결
  static List<LaunchTrackPoint> _linkLaunchTrack(
    AnalysisSettings settings,
    List<AlignedFrame> alignedFrames,
    FrameBlobCache blobCache,
    RestBall restBall,
    int impactIndex,
  ) {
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
    return LaunchTrackLinker.link(
      blobsByFrame: blobsByFrame,
      anchorX: restBall.centerX,
      anchorY: restBall.centerY,
      diameter: restBall.diameter,
      impactFrameIndex: impactIndex,
      settings: settings,
    );
  }

  /// 타구음 대조: 허용 오차 안에서 가장 타구음다운 소리의 점수 (없으면 0)
  static double _findClickScore(
    List<SoundTransient> soundTransients,
    double impactTime,
    double frameSeconds,
  ) {
    double clickScore = 0;
    for (final SoundTransient transient in soundTransients) {
      final double soundDelay = transient.timeSeconds - impactTime;
      if (soundDelay >=
              -AnalysisSettings.soundLeadToleranceSeconds - frameSeconds &&
          soundDelay <= AnalysisSettings.soundLagToleranceSeconds) {
        clickScore = math.max(clickScore, transient.clickScore);
      }
    }
    return clickScore;
  }

  /// 프레임 중심 좌표(픽셀) > 흔들림 보정을 되돌린 화면 비율 좌표와 시각
  static TimedScreenPoint _toScreenPoint(
    List<AlignedFrame> alignedFrames,
    int frameWidth,
    int frameHeight,
    double centerX,
    double centerY,
    int frameIndex,
  ) => (
    timeSeconds: alignedFrames[frameIndex].frame.timeSeconds,
    x: (centerX + alignedFrames[frameIndex].shiftX) / frameWidth,
    y: (centerY + alignedFrames[frameIndex].shiftY) / frameHeight,
  );

  /// 궤적 초반 화면 속도를 공 지름 단위로 (지름/초)
  static double _measureScreenSpeedDiameters(
    List<AlignedFrame> alignedFrames,
    List<LaunchTrackPoint> track,
    RestBall restBall,
  ) =>
      _measureScreenSpeed(
        track,
        (int frameIndex) => alignedFrames[frameIndex].frame.timeSeconds,
      ) /
      restBall.diameter;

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

/// 속도 검사 결과: 슬로모션 판정, 궤적 점수, 발사 여부, 발사면 추정 조건
class _LaunchJudgement {
  const _LaunchJudgement({
    required this.judgement,
    required this.trackScore,
    required this.isLaunch,
    required this.condition,
    required this.rejectionReason,
  });

  final SlowMotionJudgement judgement;
  final double trackScore;
  final bool isLaunch;
  final LaunchCondition? condition;
  final String? rejectionReason;
}

/// 구간 프레임 묶음: 판정용(구간 본래 끝까지), 추적용(뒤쪽 포함 전체), 판정용 프레임의 움직임 계산 보관
typedef _FrameSet = ({
  List<AlignedFrame> judged,
  List<AlignedFrame> tracking,
  FrameBlobCache blobCache,
});

/// 화면 비율 좌표 궤적: 공 위치, 관측 점, 건전성 검사 결과 (발사 아니면 null), 끝까지 추적한 결과 (연결 점 부족이면 null)
typedef _ScreenTrajectory = ({
  TimedScreenPoint ballPoint,
  List<TimedScreenPoint> trackPoints,
  TrajectorySanityReport? sanity,
  List<TimedScreenPoint> draftPoints,
  TrackedFlight? trackedFlight,
});
