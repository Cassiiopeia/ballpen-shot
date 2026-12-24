import 'dart:ui';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_gap_bridge_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_landing_extrapolator.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/auto_track/domain/shot_shape.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 착지 외삽 단계 (#249, 끊긴 비행 잇기 뒤, 규칙·모델 공통): 관측 경로 타구마다
/// 관측 공 점(기준 프레임 좌표) > 원근 비행 맞춤 > 신뢰도 통과면 마지막 관측 뒤 정점·하강·착지 꼬리 점 추가
/// 대상 아님: 물리 초안(이미 착지까지), 땅볼, 발사 아님, 관측 경로 아님. 영상은 다시 읽지 않음
abstract final class FlightLandingStage {
  static const String _stageName = 'flightLanding';
  // 같은 시각으로 보는 점 간격 (초)
  static const double _sameTimeSeconds = 0.005;

  static Future<AutoTrackResult> apply({
    required AutoTrackResult trackedResult,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
  }) async {
    final double frameWidth = videoInfo.analysisWidth.toDouble();
    final double frameHeight = videoInfo.analysisHeight.toDouble();
    final int candidateCount =
        trackedResult.confirmedShots.length +
        trackedResult.possibleShots.length;
    int doneCount = 0;
    Future<List<AutoTrackCandidate>> applyAll(
      List<AutoTrackCandidate> candidates,
    ) async {
      final List<AutoTrackCandidate> extended = <AutoTrackCandidate>[];
      for (final AutoTrackCandidate candidate in candidates) {
        extended.add(
          isEligible(candidate)
              ? await run.timeStage(
                  _stageName,
                  () => extendOneOffMainIsolate(
                    candidate,
                    frameWidth: frameWidth,
                    frameHeight: frameHeight,
                    videoDurationSeconds: trackedResult.videoDurationSeconds,
                  ),
                )
              : candidate,
        );
        run.report(
          AutoTrackStage.buildingTrajectory,
          FlightGapBridgeStage.progressEnd +
              (1 - FlightGapBridgeStage.progressEnd) *
                  ++doneCount /
                  candidateCount,
        );
      }
      return extended;
    }

    return AutoTrackResult(
      confirmedShots: await applyAll(trackedResult.confirmedShots),
      possibleShots: await applyAll(trackedResult.possibleShots),
      framesPerSecond: trackedResult.framesPerSecond,
      stageMilliseconds: trackedResult.stageMilliseconds,
      videoDurationSeconds: trackedResult.videoDurationSeconds,
    );
  }

  /// 외삽 대상: 관측 경로를 따르는 발사 타구 (초안·땅볼·이미 외삽한 타구 제외)
  static bool isEligible(AutoTrackCandidate candidate) =>
      candidate.kind == ImpactCandidateKind.ballLaunch &&
      candidate.isObservedTrack &&
      !candidate.hasTrajectoryDraft &&
      candidate.shotShape != ShotShape.ground &&
      candidate.extrapolatedTail == null &&
      candidate.points.length >= 2;

  /// 후보 하나: 관측 점 모으기 > 맞춤 > 꼬리 (신뢰도 미달이면 그대로, 꼬리는 영상 끝까지)
  static AutoTrackCandidate extendOne(
    AutoTrackCandidate candidate, {
    required double frameWidth,
    required double frameHeight,
    double videoDurationSeconds = 0,
  }) {
    final _LandingFitInput input = _prepareFitInput(
      candidate,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
    return _attachTail(
      candidate,
      input,
      _fitFlight(input.fitRequest),
      videoDurationSeconds: videoDurationSeconds,
    );
  }

  /// extendOne 과 같은 결과, 맞춤만 별도 isolate (LM 맞춤이 메인 isolate 를 수 초 막지 않게, #281)
  static Future<AutoTrackCandidate> extendOneOffMainIsolate(
    AutoTrackCandidate candidate, {
    required double frameWidth,
    required double frameHeight,
    double videoDurationSeconds = 0,
  }) async {
    final _LandingFitInput input = _prepareFitInput(
      candidate,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
    return _attachTail(
      candidate,
      input,
      await tracedCompute(_fitFlight, input.fitRequest, workName: 'landingFit'),
      videoDurationSeconds: videoDurationSeconds,
    );
  }

  /// 후보 > 맞춤 입력 (관측 점·정지 공을 기준 프레임 픽셀로)
  static _LandingFitInput _prepareFitInput(
    AutoTrackCandidate candidate, {
    required double frameWidth,
    required double frameHeight,
  }) {
    final CameraMotionTrack? motion = candidate.cameraMotion;
    TimedPixelPoint toReferencePixels(TrajectoryPoint point) {
      final Offset reference =
          motion?.toReferencePosition(point.position, point.time) ??
          point.position;
      return (
        timeSeconds: TrajectoryCurveFitting.toSeconds(point.time),
        x: reference.dx * frameWidth,
        y: reference.dy * frameHeight,
      );
    }

    final List<TimedPixelPoint> observed = <TimedPixelPoint>[
      for (final TrajectoryPoint point in _collectObservedPoints(candidate))
        toReferencePixels(point),
    ];
    return (
      fitRequest: (
        ballPoint: toReferencePixels(candidate.points.first),
        points: observed,
        frameWidth: frameWidth,
        frameHeight: frameHeight,
      ),
      motion: motion,
    );
  }

  /// 원근 비행 맞춤 (isolate 진입점이라 로그 없음, 로그는 _attachTail 에서)
  static PerspectiveFlight? _fitFlight(_FlightFitRequest request) =>
      PerspectiveFlightFitter.fit(
        ballPoint: request.ballPoint,
        points: request.points,
        frameWidth: request.frameWidth,
        frameHeight: request.frameHeight,
      );

  /// 맞춘 비행 > 신뢰도 판정 > 꼬리 점 붙인 후보 (미달이면 그대로)
  static AutoTrackCandidate _attachTail(
    AutoTrackCandidate candidate,
    _LandingFitInput input,
    PerspectiveFlight? flight, {
    required double videoDurationSeconds,
  }) {
    final List<TimedPixelPoint> observed = input.fitRequest.points;
    final double frameWidth = input.fitRequest.frameWidth;
    final double frameHeight = input.fitRequest.frameHeight;
    final CameraMotionTrack? motion = input.motion;
    final FlightLandingTail? extendedTail = flight == null
        ? null
        : FlightLandingExtrapolator.extend(
            flight: flight,
            observed: observed,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            videoEndSeconds: videoDurationSeconds,
          );
    // 점이 적은 관측은 완전 신뢰만 인정
    final bool isTooShortForPartialTrust =
        observed.length < PerspectiveFlightFitter.reliablePointCount &&
        !(extendedTail?.isFullTrust ?? false);
    // 몇 프레임만 보였어도 점이 진하고 맞춤 오차가 작으면(완전 신뢰) 이어 그림
    final bool isTrustedStrongShortFlight =
        candidate.isStrongLaunchFlight &&
        observed.length >= PerspectiveFlightFitter.minimumPointCount &&
        observed.length < PerspectiveFlightFitter.reliablePointCount &&
        (extendedTail?.isFullTrust ?? false);
    // 하강을 못 본 비행(긴 공백 뒤 점 버림)은 비율이 비현실적이면 착지를 내지 않음 (#395)
    final bool isUnrealisticAfterGap =
        !isTrustedStrongShortFlight &&
        candidate.isFlightTailDroppedAfterGap &&
        flight != null &&
        !PerspectiveFlightFitter.isApexCarryRatioRealistic(flight);
    final FlightLandingTail? tail =
        isTooShortForPartialTrust || isUnrealisticAfterGap
        ? null
        : extendedTail;
    _log(candidate, observed, flight, tail);
    if (tail == null) return candidate;
    final List<TrajectoryPoint> snappedPoints = _snapPointsToFlight(
      candidate.points,
      flight!,
      motion,
      frameWidth,
      frameHeight,
    );
    _logSnap(candidate.points, snappedPoints, frameWidth, frameHeight);
    final Duration tailStart = candidate.points.last.time;
    final List<TrajectoryPoint> tailPoints = <TrajectoryPoint>[
      for (final TimedPixelPoint point in tail.points)
        _toFramePoint(point, motion, frameWidth, frameHeight),
    ];
    return candidate.withLandingTail(
      points: <TrajectoryPoint>[...snappedPoints, ...tailPoints],
      cameraMotion: motion,
      // 끝만 옅게 하던 구간(뒤에 관측 점 없음)은 꼬리가 이어지므로 뺌
      // 완전 신뢰가 아닌 짧은 꼬리는 통째로 옅게 (끝 가상 구간이라 착지 표시 없음)
      virtualSpans: <TrajectoryVirtualSpan>[
        for (final TrajectoryVirtualSpan span in candidate.virtualSpans)
          if (span.end < tailStart) span,
        if (!tail.isFullTrust)
          TrajectoryVirtualSpan(start: tailStart, end: tailPoints.last.time),
      ],
      visibleUntil: candidate.visibleUntil,
      extrapolatedTail: TrajectoryExtrapolatedTail(
        start: tailStart,
        isLandingReached: tail.isLandingReached,
      ),
    );
  }

  /// 관측 점 > 맞춘 비행 위 같은 시각 위치 (첫 점 정지 공은 그대로)
  /// 맞춤이 믿을 만한 뒤라 점 노이즈·마지막 점 오탐이 선에 혹·갈고리로 남지 않고, 꼬리와 이음새 차이도 없음
  static List<TrajectoryPoint> _snapPointsToFlight(
    List<TrajectoryPoint> points,
    PerspectiveFlight flight,
    CameraMotionTrack? motion,
    double frameWidth,
    double frameHeight,
  ) {
    return <TrajectoryPoint>[
      for (final (int index, TrajectoryPoint point) in points.indexed)
        index == 0
            ? point
            : _toSnappedPoint(point, flight, motion, frameWidth, frameHeight),
    ];
  }

  /// 점 하나 > 맞춘 비행 위 같은 시각 위치 (비행이 그 시각을 못 그리면 그대로)
  static TrajectoryPoint _toSnappedPoint(
    TrajectoryPoint point,
    PerspectiveFlight flight,
    CameraMotionTrack? motion,
    double frameWidth,
    double frameHeight,
  ) {
    final double timeSeconds = TrajectoryCurveFitting.toSeconds(point.time);
    final ({double x, double y})? model = flight.positionAt(timeSeconds);
    if (model == null) return point;
    return _toFramePoint(
      (timeSeconds: timeSeconds, x: model.x, y: model.y),
      motion,
      frameWidth,
      frameHeight,
    );
  }

  /// 맞춤용 관측 점 (각 시각 프레임 좌표, 시간순): 잡힌 공 점 + 잇기로 붙은 하강 점 + 편집 점 마지막
  /// 정지 공(첫 점)·가상 구간 안쪽·마지막 편집 점 뒤(잘라 낸 오검출)는 제외, 마지막 편집 점이 꼬리 시작
  /// 진한 발사 점이 맞춤 최소 점 수에 모자라면 가상 구간 안의 잡힌 점은 남김
  static List<TrajectoryPoint> _collectObservedPoints(
    AutoTrackCandidate candidate,
  ) {
    final List<TrajectoryPoint> observed = _filterObservedPoints(candidate);
    return candidate.isStrongLaunchFlight &&
            observed.length < PerspectiveFlightFitter.minimumPointCount
        ? _filterObservedPoints(candidate, isLaunchPointKeptInVirtualSpan: true)
        : observed;
  }

  static List<TrajectoryPoint> _filterObservedPoints(
    AutoTrackCandidate candidate, {
    bool isLaunchPointKeptInVirtualSpan = false,
  }) {
    final Duration ballTime = candidate.points.first.time;
    final TrajectoryPoint lastPoint = candidate.points.last;
    final List<TrajectoryPoint> pool =
        <TrajectoryPoint>[
          ...candidate.launchPoints,
          ...candidate.points.skip(1),
        ]..sort(
          (TrajectoryPoint first, TrajectoryPoint second) =>
              first.time.compareTo(second.time),
        );
    final List<TrajectoryPoint> observed = <TrajectoryPoint>[];
    for (final TrajectoryPoint point in pool) {
      final bool isInsideVirtualSpan =
          !(isLaunchPointKeptInVirtualSpan &&
              candidate.launchPoints.contains(point)) &&
          candidate.virtualSpans.any(
            (TrajectoryVirtualSpan span) => span.isStrictlyInside(point.time),
          );
      final bool isTooCloseToPrevious =
          observed.isNotEmpty &&
          TrajectoryCurveFitting.toSeconds(point.time - observed.last.time) <
              _sameTimeSeconds;
      if (point.time <= ballTime ||
          isInsideVirtualSpan ||
          isTooCloseToPrevious ||
          TrajectoryCurveFitting.toSeconds(lastPoint.time - point.time) <
              _sameTimeSeconds) {
        continue;
      }
      observed.add(point);
    }
    return observed..add(lastPoint);
  }

  /// 기준 프레임 픽셀 > 그 시각 프레임 좌표 점
  static TrajectoryPoint _toFramePoint(
    TimedPixelPoint point,
    CameraMotionTrack? motion,
    double frameWidth,
    double frameHeight,
  ) {
    final Duration time = Duration(
      microseconds: (point.timeSeconds * Duration.microsecondsPerSecond)
          .round(),
    );
    final Offset reference = Offset(
      point.x / frameWidth,
      point.y / frameHeight,
    );
    return TrajectoryPoint(
      time: time,
      position: motion?.toFramePosition(reference, time) ?? reference,
    );
  }

  /// 점이 맞춘 비행 위로 옮겨진 거리 로그 (픽셀, 첫 점 제외)
  static void _logSnap(
    List<TrajectoryPoint> before,
    List<TrajectoryPoint> after,
    double frameWidth,
    double frameHeight,
  ) {
    final List<double> movedPixels = <double>[
      for (int index = 1; index < before.length; index++)
        Offset(
          (after[index].position.dx - before[index].position.dx) * frameWidth,
          (after[index].position.dy - before[index].position.dy) * frameHeight,
        ).distance,
    ]..sort();
    if (movedPixels.isEmpty) return;
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight landing : snapped points=${movedPixels.length}'
      ' median=${movedPixels[movedPixels.length ~/ 2].toStringAsFixed(1)}px'
      ' max=${movedPixels.last.toStringAsFixed(1)}px',
    );
  }

  static void _log(
    AutoTrackCandidate candidate,
    List<TimedPixelPoint> observed,
    PerspectiveFlight? flight,
    FlightLandingTail? tail,
  ) {
    final String fitSummary = flight == null
        ? 'no fit'
        : 'speed=${flight.speedMetersPerSecond.toStringAsFixed(1)}'
              ' elevation=${flight.elevationRadians.toStringAsFixed(2)}'
              ' carry=${flight.carryMeters.round()}m'
              ' apex=${flight.apexHeightMeters.round()}m'
              ' landing=${flight.landingTimeSeconds.toStringAsFixed(2)}s';
    final String outcome = tail == null
        ? 'rejected'
        // landing 착지까지, cut 완전 신뢰지만 영상 끝·그릴 범위에서 끊김, partial 짧게 옅게
        : '${tail.isLandingReached ? 'landing' : (tail.isFullTrust ? 'cut' : 'partial')}'
              ' tail=${tail.points.length}'
              ' error=${tail.fitErrorPixels.toStringAsFixed(1)}';
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight landing : impact=${candidate.impactTime.inMilliseconds}ms'
      ' observed=${observed.length} $fitSummary > $outcome'
      ' points=${observed.map((TimedPixelPoint point) => '${point.timeSeconds.toStringAsFixed(3)}:${point.x.round()},${point.y.round()}').join(' ')}',
    );
  }
}

/// 맞춤 isolate 로 보내는 값 (기준 프레임 픽셀)
typedef _FlightFitRequest = ({
  TimedPixelPoint ballPoint,
  List<TimedPixelPoint> points,
  double frameWidth,
  double frameHeight,
});

/// 맞춤 입력 + 꼬리를 그 시각 프레임 좌표로 되돌릴 카메라 움직임
typedef _LandingFitInput = ({
  _FlightFitRequest fitRequest,
  CameraMotionTrack? motion,
});
