import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/trajectory/domain/followed_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/monotone_progress_map.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fold_fitter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shape_fitter.dart';

/// 궤적 곡선: 찍은 점 > 하나의 2차 곡선 피팅(모양) + 단조 시각 보간(진행률), 진행률 0..1
/// 모양은 시각과 무관하게 고정이라 시각 t까지 잘라 그려도 앞부분은 변하지 않음
@immutable
class TrajectoryCurve {
  const TrajectoryCurve._({
    required List<TrajectoryPoint> keptPoints,
    required this.samples,
    required this.droppedPointCount,
    TrajectoryPath? path,
    this.isPathFollowing = false,
    double startParameter = 0,
    double endParameter = 0,
    MonotoneProgressMap? progressMap,
  }) : _keptPoints = keptPoints,
       _path = path,
       _startParameter = startParameter,
       _endParameter = endParameter,
       _progressMap = progressMap;

  /// 찍은 점(시간순) > 곡선. 0개 empty, 1개 표본 1개, 2개 직선
  /// isOutlierRejectionEnabled: 곡선에서 크게 벗어난 점을 모양 계산에서 제외 (자동 감지 점용)
  /// isPathFollowing: 곡선 피팅 없이 점을 그대로 지남 (땅볼)
  factory TrajectoryCurve.fromPoints(
    List<TrajectoryPoint> points, {
    bool isOutlierRejectionEnabled = false,
    bool isPathFollowing = false,
  }) {
    final List<TrajectoryPoint> distinctTimePoints = _keepOnePerTime(points);
    if (distinctTimePoints.isEmpty) return empty;
    if (distinctTimePoints.length == 1) {
      return TrajectoryCurve._(
        keptPoints: List<TrajectoryPoint>.unmodifiable(distinctTimePoints),
        samples: List<Offset>.unmodifiable(<Offset>[
          distinctTimePoints.first.position,
        ]),
        droppedPointCount: 0,
      );
    }
    if (isPathFollowing) return TrajectoryCurve._following(distinctTimePoints);
    final TrajectoryShapeFit fit = _fitShape(
      distinctTimePoints,
      isOutlierRejectionEnabled,
    );
    final List<TrajectoryPoint> keptPoints = <TrajectoryPoint>[
      for (final int index in fit.keptIndexes) distinctTimePoints[index],
    ];
    _logFit(distinctTimePoints.length, fit, isOutlierRejectionEnabled);
    final double parameterSpan = fit.endParameter - fit.startParameter;
    final MonotoneProgressMap progressMap = MonotoneProgressMap(<double>[
      for (final TrajectoryPoint point in keptPoints) _toSeconds(point.time),
    ], _buildProgresses(keptPoints, fit));
    final int sampleCount = _resolveSampleCount(keptPoints.length, fit);
    return TrajectoryCurve._(
      keptPoints: List<TrajectoryPoint>.unmodifiable(keptPoints),
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < sampleCount; index++)
          fit.path.positionAt(
            fit.startParameter + parameterSpan * index / (sampleCount - 1),
          ),
      ]),
      droppedPointCount: fit.droppedIndexes.length,
      path: fit.path,
      startParameter: fit.startParameter,
      endParameter: fit.endParameter,
      progressMap: progressMap,
    );
  }

  /// 점(시각이 다른 2개 이상) > 점을 그대로 지나는 경로
  factory TrajectoryCurve._following(List<TrajectoryPoint> points) {
    final FollowedPath path = FollowedPath.through(<Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ]);
    return TrajectoryCurve._(
      keptPoints: List<TrajectoryPoint>.unmodifiable(points),
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < path.samples.length; index++)
          path.positionAt(index / (path.samples.length - 1)),
      ]),
      droppedPointCount: 0,
      path: path,
      endParameter: 1,
      progressMap: MonotoneProgressMap(<double>[
        for (final TrajectoryPoint point in points) _toSeconds(point.time),
      ], path.knotParameters),
      isPathFollowing: true,
    );
  }

  static const TrajectoryCurve empty = TrajectoryCurve._(
    keptPoints: <TrajectoryPoint>[],
    samples: <Offset>[],
    droppedPointCount: 0,
  );

  // 곡선 모양에 쓴 점 사이 한 구간을 나누는 칸 수
  static const int samplesPerSpan = 24;

  // 머리 속도를 재는 직전 시간 (50ms)
  static const Duration velocitySampleWindow = Duration(milliseconds: 50);

  // 표본 직선과 실제 곡선 사이 허용 거리 (정규화 좌표), 표본 수 상한
  static const double _sampleChordTolerance = 0.0004;
  static const int _maximumSampleCount = 1500;

  // 피팅 로그를 남기는 오차 (정규화 좌표 RMS): 이보다 크면 이상 점 제외를 안 해도 기록
  static const double _poorFitLogResidual = 0.02;

  // 곡선 모양에 쓴 점 (시각 중복 제거, 이상 점 제외, 시간순)
  final List<TrajectoryPoint> _keptPoints;
  final TrajectoryPath? _path;
  final double _startParameter;
  final double _endParameter;
  final MonotoneProgressMap? _progressMap;

  // 정규화 좌표 표본 (진행률 균등 간격)
  final List<Offset> samples;

  // 이상 점으로 제외한 점 수
  final int droppedPointCount;

  // 점을 그대로 지나는 경로 (땅볼)
  final bool isPathFollowing;

  bool get isEmpty => _keptPoints.isEmpty;

  Duration get startTime => isEmpty ? Duration.zero : _keptPoints.first.time;

  Duration get endTime => isEmpty ? Duration.zero : _keptPoints.last.time;

  /// 영상 시각 > 진행률(0..1). 시작 전 0, 끝 이후 1, 사이는 단조 증가
  double progressAt(Duration time) {
    if (isEmpty || time < startTime) return 0;
    if (time >= endTime) return 1;
    return _progressMap!.progressAt(_toSeconds(time));
  }

  /// 영상 시각 > 머리 위치. 점이 없거나 시작 전이면 null
  Offset? positionAt(Duration time) {
    if (isEmpty || time < startTime) return null;
    return positionAtProgress(progressAt(time));
  }

  /// 영상 시각 > 머리 속도(정규화 좌표/초): 직전 window 동안의 변위 / window
  /// 시작 전 0, 시작 직후는 출발점부터의 변위만 반영, 끝난 뒤 window가 지나면 0
  Offset headVelocityAt(
    Duration time, {
    Duration window = velocitySampleWindow,
  }) {
    final Offset? headPosition = positionAt(time);
    if (headPosition == null || window <= Duration.zero) return Offset.zero;
    final Duration earlierTime = time - window;
    final Offset earlierPosition = positionAt(
      earlierTime < startTime ? startTime : earlierTime,
    )!;
    final double windowSeconds =
        window.inMicroseconds / Duration.microsecondsPerSecond;
    return (headPosition - earlierPosition) / windowSeconds;
  }

  /// 진행 구간 > 표본 목록 (양 끝은 보간한 정확한 위치)
  List<Offset> samplesBetween(double startProgress, double endProgress) {
    if (isEmpty) return const <Offset>[];
    final double clampedStartProgress = startProgress.clamp(0.0, 1.0);
    final double clampedEndProgress = endProgress.clamp(0.0, 1.0);
    if (clampedEndProgress < clampedStartProgress) return const <Offset>[];
    final int lastSampleIndex = samples.length - 1;
    final double startSampleIndex = clampedStartProgress * lastSampleIndex;
    final double endSampleIndex = clampedEndProgress * lastSampleIndex;

    final List<Offset> visibleSamples = <Offset>[
      _positionAtSampleIndex(startSampleIndex),
    ];
    for (
      int sampleIndex = startSampleIndex.floor() + 1;
      sampleIndex < endSampleIndex;
      sampleIndex++
    ) {
      visibleSamples.add(samples[sampleIndex]);
    }
    if (endSampleIndex > startSampleIndex) {
      visibleSamples.add(_positionAtSampleIndex(endSampleIndex));
    }
    return visibleSamples;
  }

  /// 진행률 > 곡선 위 정확한 위치 (점 1개면 그 점)
  Offset positionAtProgress(double progress) {
    final TrajectoryPath? path = _path;
    if (path == null) return samples.first;
    return path.positionAt(
      _startParameter + (_endParameter - _startParameter) * progress,
    );
  }

  /// 소수 표본 인덱스 > 이웃 표본 사이 선형 보간 위치
  Offset _positionAtSampleIndex(double sampleIndex) {
    final int lastSampleIndex = samples.length - 1;
    final int lowerSampleIndex = sampleIndex.floor().clamp(0, lastSampleIndex);
    final int upperSampleIndex = lowerSampleIndex + 1 > lastSampleIndex
        ? lastSampleIndex
        : lowerSampleIndex + 1;
    final double fraction = sampleIndex - lowerSampleIndex;
    if (fraction <= 0 || upperSampleIndex == lowerSampleIndex) {
      return samples[lowerSampleIndex];
    }
    return Offset.lerp(
      samples[lowerSampleIndex],
      samples[upperSampleIndex],
      fraction,
    )!;
  }

  /// 표본 수: 점 구간당 24칸, 급한 정점은 꺾여 보이지 않게 현 오차가 허용치 이하가 되도록 늘림
  static int _resolveSampleCount(int keptPointCount, TrajectoryShapeFit fit) {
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

  /// 점 > 모양 피팅: 자동 감지 점이 정점 뒤 내려오면 접힘 피팅을 먼저 시도, 안 되면 기존 피팅 (#84)
  static TrajectoryShapeFit _fitShape(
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
  static List<TrajectoryPoint> _keepOnePerTime(List<TrajectoryPoint> points) {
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
  static List<double> _buildProgresses(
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
    final double firstSeconds = _toSeconds(keptPoints.first.time);
    final double totalSeconds = _toSeconds(keptPoints.last.time) - firstSeconds;
    return <double>[
      for (final TrajectoryPoint point in keptPoints)
        (_toSeconds(point.time) - firstSeconds) / totalSeconds,
    ];
  }

  /// 피팅 로그: 이상 점을 뺐거나, 제외 기능을 켰거나, 오차가 클 때만
  static void _logFit(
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

  static double _toSeconds(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerSecond;
}
