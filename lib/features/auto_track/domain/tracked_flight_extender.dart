import 'dart:math' as math;

import 'analysis_settings.dart';
import 'flight_refitter.dart';
import 'flight_trace.dart';
import 'flight_tracker.dart';
import 'gray_frame.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'trajectory_draft_builder.dart';
import 'trajectory_sanity_checker.dart';

/// 끝까지 추적한 결과: 추적 기록, 추적 점에 다시 맞춘 궤적 초안 (맞추지 못하면 null)
class TrackedFlight {
  const TrackedFlight({required this.trace, required this.extendedDraftPoints});

  final FlightTrace trace;
  final List<TimedScreenPoint>? extendedDraftPoints;
}

/// 발사 뒤 끝까지 추적 > 추적된 모든 점에 물리식 재맞춤 > 건전성 검사 > 추적 구간은 실제 위치, 뒤는 외삽
/// 재맞춤·검사를 못 넘으면 처음 초안을 그대로 쓰도록 null (판정에는 영향 없음)
abstract final class TrackedFlightExtender {
  // 초안에 넣는 추적 점 수 상한 (처음과 마지막 포함, 고르게)
  static const int maximumDraftObservedPointCount = 14;
  // 처음 연결 뒤 새로 찾은 점이 이만큼 있어야 다시 맞춤 (그 미만은 처음 초안과 차이가 없음)
  static const int minimumFoundFrameCount = 3;
  // 재맞춤 오차 허용: 정지한 공 지름 배수 (평균 제곱근 오차, 점별 상한)
  static const double maximumRmsDiameters = 1;
  static const double maximumPointErrorDiameters = 1.5;

  /// 추적 기록은 연결 점이 3개 이상이면 항상 남김. condition이 없으면(발사 아님) 초안은 만들지 않음
  static TrackedFlight? follow({
    required List<GrayFrame> stableFrames,
    required List<LaunchTrackPoint> linkedTrack,
    required double noiseThreshold,
    required AnalysisSettings settings,
    required ScreenPointConverter toScreenPoint,
    required LaunchMotion? motion,
    required LaunchCondition? condition,
    required TimedScreenPoint ballPoint,
    required double ballDiameterPixels,
    required double videoDurationSeconds,
    required double timeScale,
  }) {
    final FlightTrace? trace = FlightTracker.track(
      stableFrames: stableFrames,
      linkedTrack: linkedTrack,
      noiseThreshold: noiseThreshold,
      settings: settings,
      toScreenPoint: toScreenPoint,
    );
    if (trace == null) return null;
    if (motion == null ||
        condition == null ||
        trace.foundFrameCount < minimumFoundFrameCount) {
      return TrackedFlight(trace: trace, extendedDraftPoints: null);
    }
    return TrackedFlight(
      trace: trace,
      extendedDraftPoints: _buildExtendedDraft(
        trace: trace,
        motion: motion,
        condition: condition,
        ballPoint: ballPoint,
        ballDiameterPixels: ballDiameterPixels,
        stableFrames: stableFrames,
        frameSeconds: settings.frameSeconds,
        videoDurationSeconds: videoDurationSeconds,
        timeScale: timeScale,
      ),
    );
  }

  /// 재맞춤 > 오차 큰 점 제외 > 초안 조립·검사 (이상이 하나라도 있으면 null)
  static List<TimedScreenPoint>? _buildExtendedDraft({
    required FlightTrace trace,
    required LaunchMotion motion,
    required LaunchCondition condition,
    required TimedScreenPoint ballPoint,
    required double ballDiameterPixels,
    required List<GrayFrame> stableFrames,
    required double frameSeconds,
    required double videoDurationSeconds,
    required double timeScale,
  }) {
    final int frameWidth = stableFrames.first.width;
    final int frameHeight = stableFrames.first.height;
    final List<TrackedFrame> foundFrames = <TrackedFrame>[
      for (final TrackedFrame frame in trace.frames)
        if (frame.isFound) frame,
    ];
    final FlightRefit? refit = FlightRefitter.fit(
      motion: motion,
      condition: condition,
      points: <TimedScreenPoint>[
        for (final TrackedFrame frame in foundFrames) frame.position,
      ],
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      ballDiameterPixels: ballDiameterPixels,
      videoDurationSeconds: videoDurationSeconds,
      timeScale: timeScale,
    );
    if (refit == null) return null;
    final List<int> inlierIndices = _listInlierIndices(
      refit.errorPixels,
      maximumPointErrorDiameters * ballDiameterPixels,
    );
    final List<TimedScreenPoint> inlierPoints = <TimedScreenPoint>[
      for (final int index in inlierIndices) foundFrames[index].position,
    ];
    final int inlierFoundCount = inlierIndices
        .where((int index) => foundFrames[index].kind == TrackedFrameKind.found)
        .length;
    if (inlierFoundCount < minimumFoundFrameCount ||
        _computeRootMeanSquare(refit.errorPixels, inlierIndices) >
            maximumRmsDiameters * ballDiameterPixels) {
      return null;
    }
    final TrajectorySanityReport report =
        TrajectoryDraftBuilder.buildWithSanity(
          motion: motion,
          condition: refit.condition,
          ballPoint: ballPoint,
          trackPoints: inlierPoints,
          frameWidth: frameWidth,
          frameHeight: frameHeight,
          videoDurationSeconds: videoDurationSeconds,
          frameSeconds: frameSeconds,
          ballDiameterPixels: ballDiameterPixels,
          timeScale: timeScale,
          observedPointLimit: maximumDraftObservedPointCount,
        );
    return report.hasIssue || report.points.isEmpty ? null : report.points;
  }

  /// 오차 한도 안인 점 번호 (마지막 inlier 뒤 점과 중간 오검출은 뺌)
  static List<int> _listInlierIndices(
    List<double> errorPixels,
    double maximumErrorPixels,
  ) {
    int lastInlierIndex = -1;
    for (int index = 0; index < errorPixels.length; index++) {
      if (errorPixels[index] <= maximumErrorPixels) lastInlierIndex = index;
    }
    return <int>[
      for (int index = 0; index <= lastInlierIndex; index++)
        if (errorPixels[index] <= maximumErrorPixels) index,
    ];
  }

  /// 고른 점들의 오차 평균 제곱근 (픽셀)
  static double _computeRootMeanSquare(
    List<double> errorPixels,
    List<int> indices,
  ) {
    if (indices.isEmpty) return 0;
    double squareSum = 0;
    for (final int index in indices) {
      squareSum += errorPixels[index] * errorPixels[index];
    }
    return math.sqrt(squareSum / indices.length);
  }
}
