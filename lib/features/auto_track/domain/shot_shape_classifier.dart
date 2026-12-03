import 'dart:math' as math;

import 'flight_trace.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'shot_shape.dart';

/// 타구 모양 분류: 추적 점이 땅볼 조건이면 ground, 아니면 발사각으로 lowLiner / highFlight
/// 땅볼 조건 2개(둘 중 하나): 올랐다가 출발 높이 쪽으로 다시 내려옴, 위로 거의 안 오르고 옆으로 감
/// 두 조건 공통: 끝까지 공 크기가 거의 줄지 않음 (멀리 날아간 공은 작아짐)
abstract final class ShotShapeClassifier {
  // 땅볼 판단에 필요한 추적 점 수 (발사 직후 연결 점만으로는 판단하지 않음)
  static const int minimumGroundPointCount = 8;
  // 크기 비교에 쓰는 처음·마지막 점 수와 마지막/처음 면적 비 하한
  static const int areaSampleCount = 3;
  static const double minimumRemainingAreaRatio = 0.5;
  // 내려옴: 정점 뒤 점 수 하한, 오른 높이 대비 다시 내려온 비율 하한
  static const int minimumDescendingPointCount = 4;
  static const double minimumReturnRatio = 0.6;
  // 평평함: 옆 이동 대비 위로 오른 높이 비율 상한, 옆 이동 하한 (화면 너비 비율)
  static const double maximumFlatRiseRatio = 0.25;
  static const double minimumFlatTravelFraction = 0.1;

  static ShotShape classify({
    required FlightTrace? trace,
    required TimedScreenPoint ballPoint,
    required double elevationDegrees,
    required int frameWidth,
    required int frameHeight,
  }) {
    final List<TrackedFrame> found = <TrackedFrame>[
      for (final TrackedFrame frame in trace?.frames ?? const <TrackedFrame>[])
        if (frame.isFound) frame,
    ];
    if (found.length >= minimumGroundPointCount &&
        _isSizeKept(found) &&
        (_hasReturnedToGround(found, ballPoint) ||
            _isFlat(found, ballPoint, frameWidth, frameHeight))) {
      return ShotShape.ground;
    }
    return elevationDegrees < LaunchConditionEstimator.typicalElevationDegrees
        ? ShotShape.lowLiner
        : ShotShape.highFlight;
  }

  static bool _isSizeKept(List<TrackedFrame> found) {
    int sumArea(Iterable<TrackedFrame> frames) => frames.fold<int>(
      0,
      (int sum, TrackedFrame frame) => sum + frame.areaPixels,
    );
    return sumArea(found.skip(found.length - areaSampleCount)) >=
        minimumRemainingAreaRatio * sumArea(found.take(areaSampleCount));
  }

  /// 화면 y는 아래가 + : 정점(가장 작은 y) 뒤 마지막 점이 오른 높이의 대부분을 다시 내려옴
  static bool _hasReturnedToGround(
    List<TrackedFrame> found,
    TimedScreenPoint ballPoint,
  ) {
    int apexIndex = 0;
    for (int index = 1; index < found.length; index++) {
      if (found[index].position.y < found[apexIndex].position.y) {
        apexIndex = index;
      }
    }
    final double rise = ballPoint.y - found[apexIndex].position.y;
    return rise > 0 &&
        found.length - 1 - apexIndex >= minimumDescendingPointCount &&
        found.last.position.y - found[apexIndex].position.y >=
            minimumReturnRatio * rise;
  }

  static bool _isFlat(
    List<TrackedFrame> found,
    TimedScreenPoint ballPoint,
    int frameWidth,
    int frameHeight,
  ) {
    final double travelPixels =
        (found.last.position.x - ballPoint.x).abs() * frameWidth;
    final double risePixels = found.fold<double>(
      0,
      (double highest, TrackedFrame frame) =>
          math.max(highest, (ballPoint.y - frame.position.y) * frameHeight),
    );
    return travelPixels >= minimumFlatTravelFraction * frameWidth &&
        risePixels <= maximumFlatRiseRatio * travelPixels;
  }
}
