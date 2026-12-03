import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fold_fitter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shape_fitter.dart';

/// 곡선 만들기 준비: 시각 중복 제거 > 모양 피팅 > 점별 진행률 > 표본 수, 피팅 로그
abstract final class TrajectoryCurveFitting {
  // 표본 직선과 실제 곡선 사이 허용 거리 (정규화 좌표), 표본 수 상한
  static const double _sampleChordTolerance = 0.0004;
  static const int _maximumSampleCount = 1500;

  // 피팅 로그를 남기는 오차 (정규화 좌표 RMS): 이보다 크면 이상 점 제외를 안 해도 기록
  static const double _poorFitLogResidual = 0.02;

  /// 표본 수: 점 구간당 24칸, 급한 정점은 꺾여 보이지 않게 현 오차가 허용치 이하가 되도록 늘림
  static int resolveSampleCount(
    int keptPointCount,
    TrajectoryShapeFit fit, {
    required int samplesPerSpan,
  }) {
    final int baseCount = (keptPointCount - 1) * samplesPerSpan + 1;
    const int lengthProbeCount = 200;
    double pathLength = 0;
    Offset previous = fit.path.positionAt(fit.startParameter);
    for (int step = 1; step <= lengthProbeCount; step++) {
      final Offset current = fit.path.positionAt(
        fit.startParameter +
            (fit.endParameter - fit.startParameter) * step / lengthProbeCount,
      );
      pathLength += (current - previous).distance;
      previous = current;
    }
    final double maximumCurvature = fit.path.maximumCurvature(
      fit.startParameter,
      fit.endParameter,
    );
    if (maximumCurvature <= 0 || !maximumCurvature.isFinite) return baseCount;
    // 반지름 R 원호를 길이 s 직선으로 근사한 오차 = s^2 / (8R)
    final double maximumStepLength = math.sqrt(
      8 * _sampleChordTolerance / maximumCurvature,
    );
    final int neededCount = (pathLength / maximumStepLength).ceil() + 1;
    return math.min(math.max(baseCount, neededCount), _maximumSampleCount);
  }

  /// 점 > 모양 피팅: 자동 감지 점이 정점 뒤 내려오면 접힘 피팅을 먼저 시도, 안 되면 기존 피팅
  static TrajectoryShapeFit fitShape(
    List<TrajectoryPoint> points,
    bool isOutlierRejectionEnabled,
  ) {
    final List<Offset> positions = <Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ];
    if (isOutlierRejectionEnabled &&
        TrajectoryFoldFitter.hasDescentAfterApex(positions)) {
      final TrajectoryShapeFit? foldFit = TrajectoryFoldFitter.fit(positions);
      if (foldFit != null) return foldFit;
    }
    return TrajectoryShapeFitter.fit(
      positions,
      isOutlierRejectionEnabled: isOutlierRejectionEnabled,
    );
  }

  /// 시각 정렬 > 같은 시각 점은 마지막 하나만 (구간 길이 0 방지)
  static List<TrajectoryPoint> keepOnePerTime(List<TrajectoryPoint> points) {
    final List<TrajectoryPoint> sorted = List<TrajectoryPoint>.of(points)
      ..sort(
        (TrajectoryPoint first, TrajectoryPoint second) =>
            first.time.compareTo(second.time),
      );
    final List<TrajectoryPoint> distinct = <TrajectoryPoint>[];
    for (final TrajectoryPoint point in sorted) {
      if (distinct.isNotEmpty && distinct.last.time == point.time) {
        distinct.removeLast();
      }
      distinct.add(point);
    }
    return distinct;
  }

  /// 남긴 점별 진행률: 곡선 위 매개변수 비율, 모든 점이 한 곳이면 시간 비율
  static List<double> buildProgresses(
    List<TrajectoryPoint> keptPoints,
    TrajectoryShapeFit fit,
  ) {
    final double parameterSpan = fit.endParameter - fit.startParameter;
    if (parameterSpan > 1e-9) {
      return <double>[
        for (final double parameter in fit.keptParameters)
          (parameter - fit.startParameter) / parameterSpan,
      ];
    }
    final double firstSeconds = toSeconds(keptPoints.first.time);
    final double totalSeconds = toSeconds(keptPoints.last.time) - firstSeconds;
    return <double>[
      for (final TrajectoryPoint point in keptPoints)
        (toSeconds(point.time) - firstSeconds) / totalSeconds,
    ];
  }

  /// 피팅 로그: 이상 점을 뺐거나, 제외 기능을 켰거나, 오차가 클 때만
  static void logFit(
    int pointCount,
    TrajectoryShapeFit fit,
    bool isOutlierRejectionEnabled,
  ) {
    final bool isNoteworthy =
        fit.droppedIndexes.isNotEmpty ||
        fit.rootMeanSquareResidual > _poorFitLogResidual ||
        (isOutlierRejectionEnabled && pointCount >= 3);
    if (!isNoteworthy) return;
    AppLogger.info(
      'trajectory curve',
      'fitted points=$pointCount kept=${fit.keptIndexes.length}'
          ' dropped=${fit.droppedIndexes.length}'
          ' rms=${fit.rootMeanSquareResidual.toStringAsFixed(4)}'
          ' max=${fit.maximumResidual.toStringAsFixed(4)}'
          ' bendLength=${fit.path.bend.distance.toStringAsFixed(3)}',
    );
  }

  static double toSeconds(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerSecond;
}
