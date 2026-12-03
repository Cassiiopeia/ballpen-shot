import 'dart:math' as math;

import 'analysis_settings.dart';
import 'rest_ball.dart';
import 'rest_ball_finder.dart';

/// 정지 공 창 연결: 창별 공 모양 > 같은 자리끼리 잇기 > 최소 정지 시간 이상 (약한 창 포함은 약한 근거)
abstract final class RestBallLinker {
  /// 창별 공 모양 > 정지 공: 기준 밝기만으로 이은 것 + 약한 창을 이어야만 성립하는 것(약한 근거 표시)
  static List<RestBall> link(
    List<List<BallShape>> shapesByWindow,
    AnalysisSettings settings,
  ) {
    final List<RestBall> strongBalls = _linkWindows(
      <List<BallShape>>[
        for (final List<BallShape> shapes in shapesByWindow)
          <BallShape>[
            for (final BallShape shape in shapes)
              if (!shape.isWeak) shape,
          ],
      ],
      settings,
      isWeaklySupported: false,
    );
    return <RestBall>[
      ...strongBalls,
      for (final RestBall candidate in _linkWindows(
        shapesByWindow,
        settings,
        isWeaklySupported: true,
      ))
        if (!strongBalls.any((RestBall ball) => _isSameRest(ball, candidate)))
          candidate,
    ];
  }

  /// 창 사이로 이어지는 정지 공 (기준 밝기 창이 하나 이상, 최소 정지 창 수 이상만)
  static List<RestBall> _linkWindows(
    List<List<BallShape>> shapesByWindow,
    AnalysisSettings settings, {
    required bool isWeaklySupported,
  }) {
    const int windowFrames = AnalysisSettings.restWindowFrames;
    final List<_RestTrack> restTracks = <_RestTrack>[];
    for (final (int windowIndex, List<BallShape> shapes)
        in shapesByWindow.indexed) {
      final int windowStart = windowIndex * windowFrames;
      for (final BallShape shape in shapes) {
        final _RestTrack? matchedTrack = _findMatchingTrack(
          restTracks,
          shape,
          windowStart,
        );
        if (matchedTrack == null) {
          restTracks.add(
            _RestTrack(shape, windowStart, windowStart + windowFrames),
          );
        } else {
          matchedTrack.endCoarseIndex = windowStart + windowFrames;
          matchedTrack.diameters.add(shape.diameter);
          matchedTrack.hasStrongShape |= !shape.isWeak;
        }
      }
    }
    final int minimumRestFrames =
        settings.minimumRestWindowCount * windowFrames;
    return <RestBall>[
      for (final _RestTrack track in restTracks)
        if (track.hasStrongShape &&
            track.endCoarseIndex - track.firstCoarseIndex >= minimumRestFrames)
          RestBall(
            centerX: track.centerX,
            centerY: track.centerY,
            diameter: _median(track.diameters),
            firstCoarseIndex: track.firstCoarseIndex,
            endCoarseIndex: track.endCoarseIndex,
            isWeaklySupported: isWeaklySupported,
          ),
    ];
  }

  /// 같은 자리의 겹치는 정지 구간
  static bool _isSameRest(RestBall first, RestBall second) =>
      (first.centerX - second.centerX).abs() <
          RestBallFinder.sameBallDistance &&
      (first.centerY - second.centerY).abs() <
          RestBallFinder.sameBallDistance &&
      first.firstCoarseIndex < second.endCoarseIndex &&
      second.firstCoarseIndex < first.endCoarseIndex;

  /// 직전 창까지 이어진 같은 위치의 정지 후보
  static _RestTrack? _findMatchingTrack(
    List<_RestTrack> restTracks,
    BallShape shape,
    int windowStart,
  ) {
    for (final _RestTrack track in restTracks) {
      final double distance = math.sqrt(
        math.pow(track.centerX - shape.centerX, 2) +
            math.pow(track.centerY - shape.centerY, 2),
      );
      if (distance < RestBallFinder.sameBallDistance &&
          track.endCoarseIndex >= windowStart) {
        return track;
      }
    }
    return null;
  }

  static double _median(List<double> diameterSamples) {
    final List<double> sorted = List<double>.of(diameterSamples)..sort();
    final int middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}

/// 창 하나에서 찾은 공 모양: 위치와 지름 (분석 해상도 픽셀)
class BallShape {
  const BallShape(
    this.centerX,
    this.centerY,
    this.diameter, {
    this.isWeak = false,
  });

  final double centerX;
  final double centerY;
  final double diameter;
  // 약한 밝기 기준으로만 잡힘
  final bool isWeak;
}

/// 창 사이로 이어지는 정지 후보 (위치는 처음 찾은 값 유지)
class _RestTrack {
  _RestTrack(BallShape shape, this.firstCoarseIndex, this.endCoarseIndex)
    : centerX = shape.centerX,
      centerY = shape.centerY,
      diameters = <double>[shape.diameter],
      hasStrongShape = !shape.isWeak;

  final double centerX;
  final double centerY;
  final int firstCoarseIndex;
  int endCoarseIndex;
  final List<double> diameters;
  bool hasStrongShape;
}
