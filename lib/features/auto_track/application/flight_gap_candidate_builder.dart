import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_descent_reader.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_gap_bridger.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/auto_track/domain/shot_shape.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 끊긴 비행 잇기 결과 후보 만들기 (#177): 잇기 대상 판단, 가상 점·가상 구간, 기준 좌표 변환
abstract final class FlightGapCandidateBuilder {
  /// 채택: 상승 + 빈 구간 순번마다 곡선 위 가상 점(그 시각 프레임 좌표) + 하강, 빈 구간을 가상 구간으로
  static AutoTrackCandidate withBridge(
    AutoTrackCandidate candidate,
    List<TrajectoryPoint> descentPoints,
    ProjectiveParabola curve,
    CameraMotionTrack? motion,
    SourceSize size,
  ) {
    final Duration gapStart = candidate.points.last.time;
    final Duration gapEnd = descentPoints.first.time;
    final double frameSeconds = 1 / FlightDescentReader.sampledFramesPerSecond;
    final List<TrajectoryPoint> virtualPoints = <TrajectoryPoint>[];
    for (
      double time = gapStart.inMicroseconds / 1e6 + frameSeconds;
      time < gapEnd.inMicroseconds / 1e6 - frameSeconds / 2;
      time += frameSeconds
    ) {
      final ({double x, double y}) reference = curve.positionAt(time);
      final Duration pointTime = Duration(
        microseconds: (time * Duration.microsecondsPerSecond).round(),
      );
      final Offset referencePosition = Offset(
        reference.x / size.width,
        reference.y / size.height,
      );
      virtualPoints.add(
        TrajectoryPoint(
          time: pointTime,
          position:
              motion?.toFramePosition(referencePosition, pointTime) ??
              referencePosition,
        ),
      );
    }
    return candidate.withFlightGapBridge(
      points: <TrajectoryPoint>[
        ...candidate.points,
        ...virtualPoints,
        ...descentPoints,
      ],
      cameraMotion: motion,
      virtualSpans: <TrajectoryVirtualSpan>[
        TrajectoryVirtualSpan(start: gapStart, end: gapEnd),
      ],
      visibleUntil: candidate.visibleUntil,
    );
  }

  /// 하강 없음: 마지막 fadeDuration 을 가상 구간으로 (외삽하지 않음, 첫 점 앞으로는 넘지 않음)
  static AutoTrackCandidate withRiseOnlyFade(
    AutoTrackCandidate candidate,
    Duration fadeDuration,
  ) {
    final Duration end = candidate.points.last.time;
    final Duration start = end - fadeDuration;
    if (start <= candidate.points.first.time) return candidate;
    return candidate.withFlightGapBridge(
      points: candidate.points,
      cameraMotion: candidate.cameraMotion,
      virtualSpans: <TrajectoryVirtualSpan>[
        TrajectoryVirtualSpan(start: start, end: end),
      ],
      visibleUntil: candidate.visibleUntil,
    );
  }

  /// 잇기 대상: 땅볼이 아니고 상승 점이 충분하며 마지막 3점이 계속 위로 (화면 y 감소)
  static bool isRisingAtEnd(AutoTrackCandidate candidate) {
    final List<TrajectoryPoint> points = candidate.points;
    if (candidate.shotShape == ShotShape.ground ||
        points.length < FlightGapBridger.minimumRisePointCount) {
      return false;
    }
    final int last = points.length - 1;
    return points[last].position.dy < points[last - 1].position.dy &&
        points[last - 1].position.dy < points[last - 2].position.dy &&
        points[last].position.dy < points.first.position.dy;
  }

  /// 프레임 좌표 정규화 점 > 기준 프레임 px (카메라 움직임 없으면 그대로)
  static TimedPixelPoint toReferencePixels(
    TrajectoryPoint point,
    CameraMotionTrack? motion,
    SourceSize size,
  ) {
    final Offset reference =
        motion?.toReferencePosition(point.position, point.time) ??
        point.position;
    return (
      timeSeconds: point.time.inMicroseconds / 1e6,
      x: reference.dx * size.width,
      y: reference.dy * size.height,
    );
  }
}
