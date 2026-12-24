import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/followed_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/monotone_progress_map.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_apex_turn.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_blended_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_seen_split.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_pulled_path.dart';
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
  /// isSmoothFollowing: 곡선 피팅 없이 점을 매끄럽게 지남 (관측 경로에서 고른 점·손으로 끈 점, 땅볼이 아닐 때)
  factory TrajectoryCurve.fromPoints(
    List<TrajectoryPoint> points, {
    bool isOutlierRejectionEnabled = false,
    bool isPathFollowing = false,
    bool isSmoothFollowing = false,
  }) {
    final List<TrajectoryPoint> distinctTimePoints =
        TrajectoryCurveFitting.keepOnePerTime(points);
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
    if (isPathFollowing || isSmoothFollowing) {
      return TrajectoryCurve._following(
        distinctTimePoints,
        isGroundPath: isPathFollowing,
      );
    }
    final TrajectoryShapeFit fit = TrajectoryCurveFitting.fitShape(
      distinctTimePoints,
      isOutlierRejectionEnabled,
    );
    final List<TrajectoryPoint> keptPoints = <TrajectoryPoint>[
      for (final int index in fit.keptIndexes) distinctTimePoints[index],
    ];
    TrajectoryCurveFitting.logFit(
      distinctTimePoints.length,
      fit,
      isOutlierRejectionEnabled,
    );
    final double parameterSpan = fit.endParameter - fit.startParameter;
    final MonotoneProgressMap progressMap = MonotoneProgressMap(
      <double>[
        for (final TrajectoryPoint point in keptPoints)
          TrajectoryCurveFitting.toSeconds(point.time),
      ],
      TrajectoryCurveFitting.buildProgresses(keptPoints, fit),
      isLaunchStart: isOutlierRejectionEnabled,
    );
    final int sampleCount = TrajectoryCurveFitting.resolveSampleCount(
      keptPoints.length,
      fit,
      samplesPerSpan: samplesPerSpan,
    );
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

  /// 점(시각이 다른 2개 이상) > 점을 그대로 지나는 경로 (땅볼은 Catmull-Rom, 그 외 자연 3차 스플라인)
  factory TrajectoryCurve._following(
    List<TrajectoryPoint> points, {
    required bool isGroundPath,
  }) {
    final List<Offset> positions = <Offset>[
      for (final TrajectoryPoint point in points) point.position,
    ];
    final FollowedPath path = isGroundPath
        ? FollowedPath.through(positions)
        : FollowedPath.smoothThrough(positions);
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
        for (final TrajectoryPoint point in points)
          TrajectoryCurveFitting.toSeconds(point.time),
      ], path.knotParameters),
      isPathFollowing: isGroundPath,
    );
  }

  /// 두 곡선 사이 (weight 0: 이 곡선, 1: other): 곡선 종류가 바뀌는 구간용
  TrajectoryCurve blendedWith(TrajectoryCurve other, double weight) {
    if (weight <= 0 || isEmpty || other.isEmpty) return this;
    if (weight >= 1) return other;
    final TrajectoryBlendedPath path = TrajectoryBlendedPath(
      from: positionAtProgress,
      to: other.positionAtProgress,
      weight: weight,
    );
    final int sampleCount = math.max(samples.length, other.samples.length);
    return TrajectoryCurve._(
      keptPoints: other._keptPoints,
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < sampleCount; index++)
          path.positionAt(index / (sampleCount - 1)),
      ]),
      droppedPointCount: other.droppedPointCount,
      path: path,
      endParameter: 1,
      progressMap: MonotoneProgressMap(
        <double>[
          for (final TrajectoryPoint point in other._keptPoints)
            TrajectoryCurveFitting.toSeconds(point.time),
        ],
        <double>[
          for (final TrajectoryPoint point in other._keptPoints)
            lerpDouble(
              progressAt(point.time),
              other.progressAt(point.time),
              weight,
            )!,
        ],
      ),
    );
  }

  // 당기기 시작 자리의 상한 (선 길이 비율): 꼭대기가 끝에 있어도 당길 구간을 남김
  static const double _latestPullStart = 0.9;

  /// 선 끝을 landing 에 맞춘 곡선: 꼭대기 뒤만 당김, 시각과 진행률은 그대로
  TrajectoryCurve pulledTo(Offset landing) {
    final TrajectoryPath? path = _path;
    if (path == null || samples.length < 2 || samples.last == landing) {
      return this;
    }
    int apexIndex = 0;
    for (int index = 1; index < samples.length; index++) {
      if (samples[index].dy < samples[apexIndex].dy) apexIndex = index;
    }
    final double parameterSpan = _endParameter - _startParameter;
    final double apexRatio = apexIndex / (samples.length - 1);
    final TrajectoryPulledPath pulled = TrajectoryPulledPath(
      basePath: path,
      apexParameter:
          _startParameter +
          parameterSpan * math.min(apexRatio, _latestPullStart),
      endParameter: _endParameter,
      landing: landing,
    );
    return TrajectoryCurve._(
      keptPoints: _keptPoints,
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < samples.length; index++)
          pulled.positionAt(
            _startParameter + parameterSpan * index / (samples.length - 1),
          ),
      ]),
      droppedPointCount: droppedPointCount,
      path: pulled,
      isPathFollowing: isPathFollowing,
      startParameter: _startParameter,
      endParameter: _endParameter,
      progressMap: _progressMap,
    );
  }

  /// 착지까지 닿는 곡선 (#625): 점 3개에 가운데가 가장 높으면 꼭대기에서 도는 선, 그 외는 점을 매끄럽게 지남
  factory TrajectoryCurve.reachingEnd(List<TrajectoryPoint> points) {
    final List<TrajectoryPoint> timed = TrajectoryCurveFitting.keepOnePerTime(
      points,
    );
    if (timed.length != 3 ||
        !TrajectoryApexTurn.canTurnAt(
          timed[0].position,
          timed[1].position,
          timed[2].position,
        )) {
      return TrajectoryCurve.fromPoints(timed, isSmoothFollowing: true);
    }
    final FollowedPath path = FollowedPath.through(
      TrajectoryApexTurn.toSamples(
        timed[0].position,
        timed[1].position,
        timed[2].position,
      ),
    );
    return TrajectoryCurve._(
      keptPoints: List<TrajectoryPoint>.unmodifiable(timed),
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < path.samples.length; index++)
          path.positionAt(index / (path.samples.length - 1)),
      ]),
      droppedPointCount: 0,
      path: path,
      endParameter: 1,
      progressMap: MonotoneProgressMap(
        <double>[
          for (final TrajectoryPoint point in timed)
            TrajectoryCurveFitting.toSeconds(point.time),
        ],
        <double>[
          0,
          path.knotParameters[TrajectoryApexTurn.samplesPerSegment],
          1,
        ],
      ),
    );
  }

  /// 저장한 관측 선(길이 균등 표본) + 꼬리 점을 그대로 지나는 곡선 (다시 맞추지 않음)
  /// seenPoints·tailPoints: 선 위에 도달하는 시각 (관측 점은 선에서 가장 가까운 자리)
  factory TrajectoryCurve.throughSeenLine({
    required List<Offset> seenLine,
    required List<TrajectoryPoint> seenPoints,
    required List<TrajectoryPoint> tailPoints,
    double seenRatio = 1,
    Duration tailStart = Duration.zero,
  }) {
    if (seenRatio < 1) {
      return TrajectoryCurve._throughSplitLine(
        seenLine: seenLine,
        seenPoints: seenPoints,
        tailPoints: tailPoints,
        seenRatio: seenRatio,
        tailStart: tailStart,
      );
    }
    final FollowedPath path = FollowedPath.through(<Offset>[
      ...seenLine,
      for (final TrajectoryPoint point in tailPoints) point.position,
    ]);
    final List<TrajectoryPoint> timedPoints =
        TrajectoryCurveFitting.keepOnePerTime(<TrajectoryPoint>[
          ...seenPoints,
          ...tailPoints,
        ]);
    final int seenCount = timedPoints.length - tailPoints.length;
    int nearest = 0;
    final List<double> progresses = <double>[];
    for (int index = 0; index < timedPoints.length; index++) {
      if (index >= seenCount) {
        progresses.add(
          path.knotParameters[seenLine.length + index - seenCount],
        );
        continue;
      }
      // 앞 점보다 뒤에서만 찾아 진행이 되돌아가지 않게, 끝 관측 점은 선 끝
      final Offset position = timedPoints[index].position;
      for (int sample = nearest + 1; sample < seenLine.length; sample++) {
        if ((seenLine[sample] - position).distance <
            (seenLine[nearest] - position).distance) {
          nearest = sample;
        }
      }
      if (index == seenCount - 1) nearest = seenLine.length - 1;
      progresses.add(index == 0 ? 0 : path.knotParameters[nearest]);
    }
    final int sampleCount = (seenLine.length + tailPoints.length) * 4;
    return TrajectoryCurve._(
      keptPoints: List<TrajectoryPoint>.unmodifiable(timedPoints),
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < sampleCount; index++)
          path.positionAt(index / (sampleCount - 1)),
      ]),
      droppedPointCount: 0,
      path: path,
      endParameter: 1,
      progressMap: MonotoneProgressMap(<double>[
        for (final TrajectoryPoint point in timedPoints)
          TrajectoryCurveFitting.toSeconds(point.time),
      ], progresses),
    );
  }

  /// 관측 선을 seenRatio 까지만 그림: 갈라지는 시각은 가장 가까운 관측 점 사이에서 정하고 꼬리 시간을 거기부터로 늘림
  factory TrajectoryCurve._throughSplitLine({
    required List<Offset> seenLine,
    required List<TrajectoryPoint> seenPoints,
    required List<TrajectoryPoint> tailPoints,
    required double seenRatio,
    required Duration tailStart,
  }) {
    final List<Offset> drawnLine = TrajectorySeenSplit.toLine(
      seenLine,
      seenRatio,
    );
    final Duration splitTime = TrajectorySeenSplit.toTime(
      seenLine,
      seenPoints,
      seenRatio,
    );
    final Duration end = tailPoints.last.time;
    final double stretch =
        (end - splitTime).inMicroseconds / (end - tailStart).inMicroseconds;
    return TrajectoryCurve.throughSeenLine(
      seenLine: drawnLine,
      seenPoints: <TrajectoryPoint>[
        for (final TrajectoryPoint point in seenPoints)
          if (point.time < splitTime) point,
        TrajectoryPoint(time: splitTime, position: drawnLine.last),
      ],
      tailPoints: <TrajectoryPoint>[
        for (final TrajectoryPoint point in tailPoints)
          TrajectoryPoint(
            time: splitTime + (point.time - tailStart) * stretch,
            position: point.position,
          ),
      ],
    );
  }

  /// 시각별 점(2개 이상, 촘촘함)을 그대로 지나는 곡선: 선 위의 도달 시각이 점 시각 그대로
  factory TrajectoryCurve.throughTimedPath(List<TrajectoryPoint> points) {
    final List<TrajectoryPoint> timed = TrajectoryCurveFitting.keepOnePerTime(
      points,
    );
    final FollowedPath path = FollowedPath.through(<Offset>[
      for (final TrajectoryPoint point in timed) point.position,
    ]);
    final int sampleCount = timed.length * 2;
    return TrajectoryCurve._(
      keptPoints: List<TrajectoryPoint>.unmodifiable(timed),
      samples: List<Offset>.unmodifiable(<Offset>[
        for (int index = 0; index < sampleCount; index++)
          path.positionAt(index / (sampleCount - 1)),
      ]),
      droppedPointCount: 0,
      path: path,
      endParameter: 1,
      progressMap: MonotoneProgressMap(<double>[
        for (final TrajectoryPoint point in timed)
          TrajectoryCurveFitting.toSeconds(point.time),
      ], path.knotParameters),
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
    return _progressMap!.progressAt(TrajectoryCurveFitting.toSeconds(time));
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
}
