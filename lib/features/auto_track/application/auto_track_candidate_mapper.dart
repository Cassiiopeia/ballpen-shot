import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_direction_prior.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 감지 후보 > 화면용 후보: 적용할 점 목록을 고르고 영상 길이·화면 안으로 정리
abstract final class AutoTrackCandidateMapper {
  // 초안 없이 발사 직후 점만 올릴 때의 최대 점 수 (공 위치 포함)
  static const int maximumLaunchPointCount = 6;
  // 점 사이 최소 시간 간격 (ms): 편집기가 같은 시각으로 보는 범위보다 큼
  static const int minimumPointGapMilliseconds = 10;

  static AutoTrackCandidate toCandidate(
    ImpactCandidate candidate,
    Duration videoDuration,
  ) {
    // 발사 방향 사전 조건 위반은 확정 판정에서 후보로 내려가므로 사유만 기록
    final String? directionViolation = LaunchDirectionPrior.findViolation(
      candidate,
    );
    if (directionViolation != null) {
      AppLogger.info(
        'launch direction',
        'rejected t=${candidate.timeSeconds.toStringAsFixed(2)} :'
            ' $directionViolation',
      );
    }
    final bool hasTrajectoryDraft = candidate.draftPoints.isNotEmpty;
    final List<TimedScreenPoint> sourcePoints = hasTrajectoryDraft
        ? candidate.draftPoints
        : _listLaunchPoints(candidate);
    return AutoTrackCandidate(
      impactTime: _toDuration(candidate.timeSeconds, videoDuration),
      confidence: candidate.confidence,
      kind: candidate.kind,
      points: _toTrajectoryPoints(sourcePoints, videoDuration),
      launchPoints: _toTrajectoryPoints(candidate.trackPoints, videoDuration),
      hasTrajectoryDraft: hasTrajectoryDraft,
      clickScore: candidate.clickScore,
      screenSpeedDiametersPerSecond: candidate.screenSpeedDiametersPerSecond,
      launchSpeedMetersPerSecond: candidate.launchSpeedMetersPerSecond,
      isSlowMotionSuspected: candidate.isSlowMotionSuspected,
      launchElevationDegrees: candidate.launchElevationDegrees,
      backspinRpm: candidate.backspinRpm,
      clubCategoryName: candidate.clubCategory?.name,
    );
  }

  /// 초안이 없을 때: 공 위치(임팩트 시각) + 발사 직후 점을 고르게 솎은 것
  static List<TimedScreenPoint> _listLaunchPoints(ImpactCandidate candidate) {
    final double? ballX = candidate.ballX;
    final double? ballY = candidate.ballY;
    if (ballX == null || ballY == null) return const <TimedScreenPoint>[];
    final List<TimedScreenPoint> launchPoints = <TimedScreenPoint>[
      (timeSeconds: candidate.timeSeconds, x: ballX, y: ballY),
    ];
    if (candidate.kind != ImpactCandidateKind.ballLaunch) return launchPoints;
    final List<TimedScreenPoint> trackPoints = candidate.trackPoints;
    const int maximumTrackPointCount = maximumLaunchPointCount - 1;
    final int keptCount = trackPoints.length < maximumTrackPointCount
        ? trackPoints.length
        : maximumTrackPointCount;
    for (int keptIndex = 0; keptIndex < keptCount; keptIndex++) {
      // 마지막 점은 항상 포함
      final int trackIndex = keptCount == 1
          ? trackPoints.length - 1
          : (keptIndex * (trackPoints.length - 1) / (keptCount - 1)).round();
      launchPoints.add(trackPoints[trackIndex]);
    }
    return launchPoints;
  }

  /// 시간순 정렬 > 영상 길이를 넘는 점 제외 > 너무 붙은 점 제외 > 위치를 화면 안으로
  static List<TrajectoryPoint> _toTrajectoryPoints(
    List<TimedScreenPoint> screenPoints,
    Duration videoDuration,
  ) {
    final List<TimedScreenPoint> sorted =
        List<TimedScreenPoint>.of(screenPoints)..sort(
          (TimedScreenPoint first, TimedScreenPoint second) =>
              first.timeSeconds.compareTo(second.timeSeconds),
        );
    final List<TrajectoryPoint> points = <TrajectoryPoint>[];
    for (final TimedScreenPoint screenPoint in sorted) {
      final Duration time = _toDuration(screenPoint.timeSeconds, videoDuration);
      final bool isTooClose =
          points.isNotEmpty &&
          (time - points.last.time).inMilliseconds <
              minimumPointGapMilliseconds;
      if (isTooClose) continue;
      points.add(
        TrajectoryPoint(
          time: time,
          position: Offset(
            screenPoint.x.clamp(0.0, 1.0),
            screenPoint.y.clamp(0.0, 1.0),
          ),
        ),
      );
    }
    return points;
  }

  static Duration _toDuration(double timeSeconds, Duration videoDuration) {
    final Duration time = Duration(
      microseconds: (timeSeconds * Duration.microsecondsPerSecond).round(),
    );
    if (time < Duration.zero) return Duration.zero;
    return time > videoDuration ? videoDuration : time;
  }
}
