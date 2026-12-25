import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 구간 분석 결과의 시각 > 원본 영상 시각 (#738). 추적 기록(flightTrace, 디버그 표시)은 구간 기준이라 버림
AutoTrackCandidate shiftAutoTrackCandidate(
  AutoTrackCandidate candidate,
  Duration offset,
) {
  List<TrajectoryPoint> shiftPoints(List<TrajectoryPoint> points) =>
      <TrajectoryPoint>[
        for (final TrajectoryPoint point in points)
          TrajectoryPoint(time: point.time + offset, position: point.position),
      ];
  final CameraMotionTrack? cameraMotion = candidate.cameraMotion;
  final TrajectoryExtrapolatedTail? tail = candidate.extrapolatedTail;
  final Duration? visibleUntil = candidate.visibleUntil;
  return AutoTrackCandidate(
    impactTime: candidate.impactTime + offset,
    confidence: candidate.confidence,
    kind: candidate.kind,
    points: shiftPoints(candidate.points),
    launchPoints: shiftPoints(candidate.launchPoints),
    hasTrajectoryDraft: candidate.hasTrajectoryDraft,
    isObservedTrack: candidate.isObservedTrack,
    clickScore: candidate.clickScore,
    screenSpeedDiametersPerSecond: candidate.screenSpeedDiametersPerSecond,
    launchSpeedMetersPerSecond: candidate.launchSpeedMetersPerSecond,
    isSlowMotionSuspected: candidate.isSlowMotionSuspected,
    launchElevationDegrees: candidate.launchElevationDegrees,
    backspinRpm: candidate.backspinRpm,
    clubCategoryName: candidate.clubCategoryName,
    shotShape: candidate.shotShape,
    cameraMotion: cameraMotion == null
        ? null
        : CameraMotionTrack(
            samples: <CameraMotionSample>[
              for (final CameraMotionSample sample in cameraMotion.samples)
                CameraMotionSample(
                  time: sample.time + offset,
                  far: sample.far,
                  ground: sample.ground,
                ),
            ],
            layerSplitRatio: cameraMotion.layerSplitRatio,
          ),
    virtualSpans: <TrajectoryVirtualSpan>[
      for (final TrajectoryVirtualSpan span in candidate.virtualSpans)
        TrajectoryVirtualSpan(
          start: span.start + offset,
          end: span.end + offset,
        ),
    ],
    visibleUntil: visibleUntil == null ? null : visibleUntil + offset,
    // 분석 직후의 꼬리: 사용자가 고친 값(관측 선·처음 선)은 아직 없음
    extrapolatedTail: tail == null
        ? null
        : TrajectoryExtrapolatedTail(
            start: tail.start + offset,
            isLandingReached: tail.isLandingReached,
            seenRatio: tail.seenRatio,
            seenLine: tail.seenLine,
          ),
    isFlightTailDroppedAfterGap: candidate.isFlightTailDroppedAfterGap,
    isStrongLaunchFlight: candidate.isStrongLaunchFlight,
  );
}

/// 구간 분석 결과 전체를 원본 영상 시각으로 (videoDurationSeconds 는 분석한 길이 그대로: 속도 기록용)
AutoTrackResult shiftAutoTrackResult(AutoTrackResult result, Duration offset) =>
    AutoTrackResult(
      confirmedShots: <AutoTrackCandidate>[
        for (final AutoTrackCandidate shot in result.confirmedShots)
          shiftAutoTrackCandidate(shot, offset),
      ],
      possibleShots: <AutoTrackCandidate>[
        for (final AutoTrackCandidate shot in result.possibleShots)
          shiftAutoTrackCandidate(shot, offset),
      ],
      framesPerSecond: result.framesPerSecond,
      stageMilliseconds: result.stageMilliseconds,
      videoDurationSeconds: result.videoDurationSeconds,
    );
