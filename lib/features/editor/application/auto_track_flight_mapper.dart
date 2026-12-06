import '../../auto_track/application/auto_track_result.dart';
import '../../auto_track/domain/impact_candidate.dart';
import '../../auto_track/domain/shot_shape.dart';
import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/camera_motion_track.dart';
import '../../trajectory/domain/trajectory_point.dart';

/// 자동 감지 타구 <-> 저장하는 타구 (단일 변환 지점)
/// 카메라 움직임이 있으면 후보 점(각 시각 프레임 좌표) <-> 타구 점(기준 프레임 좌표) 변환 (#135)
abstract final class AutoTrackFlightMapper {
  static BallFlight toFlight(AutoTrackCandidate candidate) {
    final CameraMotionTrack? motion = candidate.cameraMotion;
    return BallFlight(
      points: motion == null
          ? candidate.points
          : <TrajectoryPoint>[
              for (final TrajectoryPoint point in candidate.points)
                TrajectoryPoint(
                  time: point.time,
                  position: motion.toReferencePosition(
                    point.position,
                    point.time,
                  ),
                ),
            ],
      impactTime: candidate.impactTime,
      isPathFollowing: candidate.shotShape == ShotShape.ground,
      isObservedTrack: candidate.isObservedTrack,
      cameraMotion: motion,
      virtualSpans: candidate.virtualSpans,
      visibleUntil: candidate.visibleUntil,
      extrapolatedTail: candidate.extrapolatedTail,
    );
  }

  static List<BallFlight> toFlights(
    List<AutoTrackCandidate> candidates,
  ) => <BallFlight>[
    for (final AutoTrackCandidate candidate in candidates) toFlight(candidate),
  ];

  /// 저장해 둔 적용 대기 타구 > 확인된 타구 (진단값은 저장하지 않아 빈 값, 점은 각 시각 프레임 좌표로)
  static AutoTrackCandidate toConfirmedCandidate(BallFlight flight) {
    final List<TrajectoryPoint> framePoints = <TrajectoryPoint>[
      for (final TrajectoryPoint point in flight.points)
        TrajectoryPoint(
          time: point.time,
          position: flight.toFramePosition(point.position, point.time),
        ),
    ];
    return AutoTrackCandidate(
      impactTime: flight.markerTime ?? Duration.zero,
      confidence: 1,
      kind: ImpactCandidateKind.ballLaunch,
      points: framePoints,
      launchPoints: framePoints,
      hasTrajectoryDraft: true,
      isObservedTrack: flight.isObservedTrack,
      clickScore: 0,
      screenSpeedDiametersPerSecond: 0,
      launchSpeedMetersPerSecond: null,
      isSlowMotionSuspected: false,
      shotShape: flight.isPathFollowing ? ShotShape.ground : null,
      cameraMotion: flight.cameraMotion,
      virtualSpans: flight.virtualSpans,
      visibleUntil: flight.visibleUntil,
      extrapolatedTail: flight.extrapolatedTail,
    );
  }

  /// 편집기를 열 때 보여 줄 결과: 적용 대기 타구(확인된 타구로) + 이번 실행에서 찾은 후보
  static AutoTrackResult toStoredResult({
    required List<BallFlight> pendingFlights,
    required AutoTrackResult? finishedResult,
  }) => AutoTrackResult(
    confirmedShots: <AutoTrackCandidate>[
      for (final BallFlight flight in pendingFlights)
        toConfirmedCandidate(flight),
    ],
    possibleShots:
        finishedResult?.possibleShots ?? const <AutoTrackCandidate>[],
    framesPerSecond: finishedResult?.framesPerSecond ?? 0,
    stageMilliseconds: const <String, int>{},
  );
}
