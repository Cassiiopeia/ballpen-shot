import 'dart:math' as math;

import 'ball_flight_tracker.dart';

/// 조명 잔상 연쇄 판정: 정지 공에서 첫 점까지 크게 건너뛴 뒤 거의 제자리에 머무는 연쇄
/// 날아간 공은 건너뛴 속력의 일부로 계속 움직임, 렌즈 잔상은 하늘의 한 점에 나타나 카메라만 따라 흔들림 (#1096)
abstract final class FlightHoverCheck {
  // 판정에 쓰는 앞쪽 점 수 (이보다 짧은 연쇄는 판정하지 않음)
  static const int checkedPointCount = 8;
  // 건너뛴 속력이 머무는 속력의 이 배수를 넘으면 잔상
  static const double maximumLeapToDriftRatio = 20;

  /// rest: 정지 공, impactFrame: 공이 떠난 프레임 (좌표는 연쇄와 같은 상자 px)
  static bool isHoveringAfterLeap(
    List<FlightChainPoint> chain, {
    required double restX,
    required double restY,
    required int impactFrame,
  }) {
    if (chain.length < checkedPointCount) return false;
    final FlightChainPoint first = chain.first;
    // 건너뛴 속력, 그 뒤 첫 점에서 가장 빨리 멀어진 속력 (px/프레임)
    final double leapSpeed =
        _distance(first.x - restX, first.y - restY) /
        math.max(1, first.frame - impactFrame);
    double driftSpeed = 0;
    for (final FlightChainPoint point
        in chain.skip(1).take(checkedPointCount - 1)) {
      driftSpeed = math.max(
        driftSpeed,
        _distance(point.x - first.x, point.y - first.y) /
            math.max(1, point.frame - first.frame),
      );
    }
    return leapSpeed > driftSpeed * maximumLeapToDriftRatio;
  }

  static double _distance(double x, double y) => math.sqrt(x * x + y * y);
}
