import 'analysis_settings.dart';
import 'camera_shift_estimator.dart';
import 'draft_consistency_check.dart';
import 'flight_tracker.dart';
import 'gray_frame.dart';
import 'ground_path_builder.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'rest_ball.dart';
import 'shot_shape.dart';
import 'shot_shape_classifier.dart';
import 'tracked_flight_extender.dart';
import 'trajectory_draft_builder.dart';
import 'trajectory_sanity_checker.dart';

/// 화면 비율 좌표 궤적: 공 위치, 관측 점, 건전성 검사 결과(발사 아니면 null), 초안, 추적 결과(연결 점 부족이면 null), 타구 모양
typedef ScreenTrajectory = ({
  TimedScreenPoint ballPoint,
  List<TimedScreenPoint> trackPoints,
  TrajectorySanityReport? sanity,
  List<TimedScreenPoint> draftPoints,
  TrackedFlight? trackedFlight,
  ShotShape? shotShape,
});

/// 화면 비율 좌표 관측: 정지 공 위치(임팩트 시각)와 발사 궤적 점
typedef ScreenObservedPoints = ({
  TimedScreenPoint ballPoint,
  List<TimedScreenPoint> trackPoints,
});

/// 궤적 조립: 화면 비율 좌표 > 비행 초안·건전성 검사 > 끝까지 추적 > 타구 모양 분류(땅볼은 추적 경로 초안)
abstract final class ScreenTrajectoryBuilder {
  /// 공·발사 궤적 점 > 흔들림 보정을 되돌린 화면 비율 좌표 (발사 방향 판정과 궤적 조립이 같이 씀)
  static ScreenObservedPoints listObservedPoints({
    required List<AlignedFrame> frames,
    required RestBall restBall,
    required int impactIndex,
    required List<LaunchTrackPoint> track,
  }) {
    final ScreenPointConverter toScreenPoint = _screenPointMapper(
      frames,
      frames.first.frame.width,
      frames.first.frame.height,
    );
    return (
      ballPoint: toScreenPoint(restBall.centerX, restBall.centerY, impactIndex),
      trackPoints: <TimedScreenPoint>[
        for (final LaunchTrackPoint point in track)
          toScreenPoint(point.centerX, point.centerY, point.frameIndex),
      ],
    );
  }

  /// judgedFrames: 판정 구간, trackingFrames: 추적용 뒤쪽 포함. condition: 발사가 아니면 null
  static ScreenTrajectory build({
    required List<AlignedFrame> judgedFrames,
    required List<AlignedFrame> trackingFrames,
    required double noiseThreshold,
    required AnalysisSettings settings,
    required double videoDurationSeconds,
    required RestBall restBall,
    required int impactIndex,
    required ScreenObservedPoints observedPoints,
    required List<LaunchTrackPoint> track,
    required LaunchMotion? motion,
    required LaunchCondition? condition,
    required double timeScale,
  }) {
    final int frameWidth = judgedFrames.first.frame.width;
    final int frameHeight = judgedFrames.first.frame.height;
    final toScreenPoint = _screenPointMapper(
      trackingFrames,
      frameWidth,
      frameHeight,
    );
    final (:ballPoint, :trackPoints) = observedPoints;
    final TrajectorySanityReport? sanity = _buildSanity(
      motion,
      condition,
      ballPoint,
      trackPoints,
      judgedFrames.first.frame,
      settings,
      videoDurationSeconds,
      restBall,
      timeScale,
    );
    // 초안이 검사를 통과한 발사만 초안을 다시 맞춤 (판정·점수는 처음 연결 점 기준 그대로)
    final bool canExtendDraft = sanity != null && !sanity.isDemoted;
    final TrackedFlight? trackedFlight = TrackedFlightExtender.follow(
      stableFrames: <GrayFrame>[
        for (final AlignedFrame aligned in trackingFrames) aligned.frame,
      ],
      linkedTrack: track,
      noiseThreshold: noiseThreshold,
      settings: settings,
      toScreenPoint: toScreenPoint,
      motion: canExtendDraft ? motion : null,
      condition: canExtendDraft ? condition : null,
      ballPoint: ballPoint,
      ballDiameterPixels: restBall.diameter,
      videoDurationSeconds: videoDurationSeconds,
      timeScale: timeScale,
    );
    final ShotShape? shotShape = _classifyShape(
      condition,
      trackedFlight,
      ballPoint,
      frameWidth,
      frameHeight,
    );
    return (
      ballPoint: ballPoint,
      trackPoints: trackPoints,
      sanity: sanity,
      draftPoints: _keepConsistentDraft(
        _selectDraft(shotShape, trackedFlight, sanity, ballPoint, settings),
        trackPoints,
      ),
      trackedFlight: trackedFlight,
      shotShape: shotShape,
    );
  }

  /// 프레임 중심 좌표(픽셀) > 흔들림 보정을 되돌린 화면 비율 좌표와 시각
  static ScreenPointConverter _screenPointMapper(
    List<AlignedFrame> frames,
    int frameWidth,
    int frameHeight,
  ) =>
      (double centerX, double centerY, int frameIndex) => (
        timeSeconds: frames[frameIndex].frame.timeSeconds,
        x: (centerX + frames[frameIndex].shiftX) / frameWidth,
        y: (centerY + frames[frameIndex].shiftY) / frameHeight,
      );

  /// 비행 초안 + 건전성 검사 (발사가 아니면 null)
  static TrajectorySanityReport? _buildSanity(
    LaunchMotion? motion,
    LaunchCondition? condition,
    TimedScreenPoint ballPoint,
    List<TimedScreenPoint> trackPoints,
    GrayFrame frame,
    AnalysisSettings settings,
    double videoDurationSeconds,
    RestBall restBall,
    double timeScale,
  ) => condition == null
      ? null
      : TrajectoryDraftBuilder.buildWithSanity(
          motion: motion!,
          condition: condition,
          ballPoint: ballPoint,
          trackPoints: trackPoints,
          frameWidth: frame.width,
          frameHeight: frame.height,
          videoDurationSeconds: videoDurationSeconds,
          frameSeconds: settings.frameSeconds,
          ballDiameterPixels: restBall.diameter,
          timeScale: timeScale,
        );

  /// 타구 모양 (발사가 아니면 null)
  static ShotShape? _classifyShape(
    LaunchCondition? condition,
    TrackedFlight? trackedFlight,
    TimedScreenPoint ballPoint,
    int frameWidth,
    int frameHeight,
  ) => condition == null
      ? null
      : ShotShapeClassifier.classify(
          trace: trackedFlight?.trace,
          ballPoint: ballPoint,
          elevationDegrees: condition.elevationDegrees,
          frameWidth: frameWidth,
          frameHeight: frameHeight,
        );

  /// 관측한 상승을 거스르는 초안은 버림 (관측 점만 그림)
  static List<TimedScreenPoint> _keepConsistentDraft(
    List<TimedScreenPoint> draftPoints,
    List<TimedScreenPoint> observedPoints,
  ) =>
      DraftConsistencyCheck.isConsistentWithObserved(
        draftPoints,
        observedPoints,
      )
      ? draftPoints
      : const <TimedScreenPoint>[];

  /// 땅볼은 추적 경로, 그 외는 다시 맞춘 비행 초안 (없으면 처음 초안)
  static List<TimedScreenPoint> _selectDraft(
    ShotShape? shotShape,
    TrackedFlight? trackedFlight,
    TrajectorySanityReport? sanity,
    TimedScreenPoint ballPoint,
    AnalysisSettings settings,
  ) => shotShape == ShotShape.ground
      ? GroundPathBuilder.build(
          trace: trackedFlight!.trace,
          ballPoint: ballPoint,
          frameSeconds: settings.frameSeconds,
        )
      : trackedFlight?.extendedDraftPoints ??
            sanity?.points ??
            const <TimedScreenPoint>[];
}
