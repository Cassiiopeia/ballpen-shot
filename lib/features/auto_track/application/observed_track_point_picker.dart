import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/observed_track_smoother.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 잡힌 공 경로 > 편집 점: 평활 > 양 끝에서 시작, 그려질 곡선의 시각별 머리와 평활 위치가 가장 먼 순번을 하나씩 추가
/// 곡선은 편집기와 같은 TrajectoryCurve(점을 매끄럽게 지남)라 고른 점만으로 평활 경로·시각을 따라감
abstract final class ObservedTrackPointPicker {
  // 평활할 최소 점 수 (공 위치 포함): 이보다 적으면 평활 근거가 부족
  static const int minimumObservedPointCount = 5;
  // 이 거리 안이면 점 추가를 멈춤 (긴 변 비율, 1920px 기준 1.5px)
  static const double maximumDeviationLongSideFraction = 1.5 / 1920;

  /// 시간순 점(첫 점 = 공 위치, 정규화 좌표) > 편집 점 (최대 maximumPointCount개, 시간순). 점이 모자라면 null
  static List<TimedScreenPoint>? pick(
    List<TimedScreenPoint> observedPoints, {
    required int maximumPointCount,
    required int frameWidth,
    required int frameHeight,
  }) {
    if (observedPoints.length < minimumObservedPointCount) return null;
    // 정규화 좌표 > 긴 변 비율 좌표 (가로·세로 같은 척도로 거리 계산)
    final int longSide = math.max(frameWidth, frameHeight);
    final double horizontalScale = frameWidth / longSide;
    final double verticalScale = frameHeight / longSide;
    final SmoothedTrack track = ObservedTrackSmoother.smooth(<TrackPosition>[
      for (final TimedScreenPoint point in observedPoints)
        (x: point.x * horizontalScale, y: point.y * verticalScale),
    ]);
    final List<TimedScreenPoint> smoothedPoints = <TimedScreenPoint>[
      for (int order = 0; order < track.keptIndexes.length; order++)
        (
          timeSeconds: observedPoints[track.keptIndexes[order]].timeSeconds,
          x: track.positions[order].x / horizontalScale,
          y: track.positions[order].y / verticalScale,
        ),
    ];
    final List<int> chosenOrders = _chooseOrders(
      smoothedPoints,
      maximumPointCount,
      horizontalScale,
      verticalScale,
    );
    return <TimedScreenPoint>[
      for (final int order in chosenOrders) smoothedPoints[order],
    ];
  }

  /// 양 끝 > 머리 이탈이 가장 큰 순번 추가 (허용 거리 안이거나 상한이면 멈춤)
  static List<int> _chooseOrders(
    List<TimedScreenPoint> smoothedPoints,
    int maximumPointCount,
    double horizontalScale,
    double verticalScale,
  ) {
    final List<int> chosenOrders = <int>[0, smoothedPoints.length - 1];
    final int pointLimit = math.min(maximumPointCount, smoothedPoints.length);
    while (chosenOrders.length < pointLimit) {
      chosenOrders.sort();
      final TrajectoryCurve curve =
          TrajectoryCurve.fromPoints(<TrajectoryPoint>[
            for (final int order in chosenOrders)
              _toTrajectoryPoint(smoothedPoints[order]),
          ], isSmoothFollowing: true);
      int worstOrder = 0;
      double worstDeviation = -1;
      for (int order = 0; order < smoothedPoints.length; order++) {
        final TimedScreenPoint point = smoothedPoints[order];
        final Offset head = curve.positionAt(_toTime(point.timeSeconds))!;
        final double deviation = math.sqrt(
          math.pow((head.dx - point.x) * horizontalScale, 2) +
              math.pow((head.dy - point.y) * verticalScale, 2),
        );
        if (deviation > worstDeviation) {
          worstDeviation = deviation;
          worstOrder = order;
        }
      }
      if (worstDeviation < maximumDeviationLongSideFraction ||
          chosenOrders.contains(worstOrder)) {
        break;
      }
      chosenOrders.add(worstOrder);
    }
    return chosenOrders..sort();
  }

  static TrajectoryPoint _toTrajectoryPoint(TimedScreenPoint point) =>
      TrajectoryPoint(
        time: _toTime(point.timeSeconds),
        position: Offset(point.x, point.y),
      );

  static Duration _toTime(double timeSeconds) => Duration(
    microseconds: (timeSeconds * Duration.microsecondsPerSecond).round(),
  );
}
