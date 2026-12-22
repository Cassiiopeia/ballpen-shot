import 'dart:math' as math;

import 'ball_flight_tracker.dart';
import 'flight_continuation_predictor.dart';

/// 비행 점 연쇄 끝 정리 (#226): 직전 움직임으로 갈 수 없는 점부터 뒤를 버림
/// 판정: 등속 외삽·등가속 외삽(#227, 정점 중력 꺾임) 위치 둘 다 <-> 실제 점 거리가 max(잡음 하한, 예상 이동 x 비율) 초과
/// (공이 구름·가장자리에 가려진 뒤 연장이 비슷한 봉우리를 받아 엉뚱한 쪽으로 끌려가는 끝 꺾임)
abstract final class FlightChainTailTrimmer {
  // 최근 속도를 재는 점 간격: 직전 점과 이만큼 앞 점 사이 평균 속도 (봉우리 흔들림 완화)
  static const int velocityPointSpan = 3;
  // 이탈 잡음 하한 (원본 px): 정점 근처 느린 공의 봉우리 흔들림·중력 꺾임 여유
  static const double deviationFloorPixels = 16;
  // 예상 이동 대비 허용 이탈 비율 (튜닝 영상 정상 연쇄 최대 0.59)
  static const double maximumDeviationShare = 1.0;
  // 점을 놓친 공백(프레임)이 이보다 길면 2차 외삽의 허용 비율을 좁힘
  static const int maximumShortGapFrames = velocityPointSpan;
  // 공백 뒤 2차 외삽 허용 비율: 먼 외삽은 예상 이동이 커져 배경 점까지 받음 (#395)
  static const double maximumGapDeviationShare = 0.25;

  /// 연쇄(프레임순) > 처음으로 갈 수 없는 점 앞까지 (판정할 최근 속도가 없는 앞 점은 항상 유지)
  static List<FlightChainPoint> trim(List<FlightChainPoint> chain) =>
      chain.sublist(0, countReachablePrefix(chain));

  /// 버린 꼬리의 첫 점이 긴 공백 뒤였는지 (공을 놓친 뒤라 하강을 못 본 비행)
  static bool isCutAfterGap(List<FlightChainPoint> chain) {
    final int cut = countReachablePrefix(chain);
    return cut < chain.length &&
        chain[cut].frame - chain[cut - 1].frame > maximumShortGapFrames;
  }

  /// 직전 움직임으로 도달 가능한 앞쪽 점 수
  static int countReachablePrefix(List<FlightChainPoint> chain) {
    for (int index = velocityPointSpan + 1; index < chain.length; index++) {
      if (!_isReachable(chain, index)) return index;
    }
    return chain.length;
  }

  /// index 점이 등속 또는 등가속 외삽 위치 근처에 있는지
  static bool _isReachable(List<FlightChainPoint> chain, int index) =>
      _isNearConstantVelocity(chain, index) ||
      _isNearConstantAcceleration(chain, index);

  /// 직전 점 + 최근 속도 x 프레임 차 근처
  static bool _isNearConstantVelocity(List<FlightChainPoint> chain, int index) {
    final FlightChainPoint start = chain[index - 1 - velocityPointSpan];
    final FlightChainPoint previous = chain[index - 1];
    final FlightChainPoint current = chain[index];
    final int spanFrames = previous.frame - start.frame;
    final int gapFrames = current.frame - previous.frame;
    if (spanFrames <= 0 || gapFrames <= 0) return true;
    final double velocityX = (previous.x - start.x) / spanFrames;
    final double velocityY = (previous.y - start.y) / spanFrames;
    return _isWithinDeviation(
      current,
      predictedX: previous.x + velocityX * gapFrames,
      predictedY: previous.y + velocityY * gapFrames,
      expectedStep: _lengthOf(velocityX, velocityY) * gapFrames,
    );
  }

  /// 앞 점들 2차 맞춤 외삽 근처 (정점에서 여러 프레임 놓친 뒤 내려오는 점)
  static bool _isNearConstantAcceleration(
    List<FlightChainPoint> chain,
    int index,
  ) {
    final FlightChainPoint previous = chain[index - 1];
    final FlightChainPoint current = chain[index];
    final ({double x, double y})? predicted =
        FlightContinuationPredictor.predictAt(<FlightFramePoint>[
          for (final FlightChainPoint point in chain.sublist(
            math.max(0, index - FlightContinuationPredictor.fitPointCount),
            index,
          ))
            (frame: point.frame, x: point.x, y: point.y),
        ], current.frame);
    if (predicted == null) return false;
    return _isWithinDeviation(
      current,
      predictedX: predicted.x,
      predictedY: predicted.y,
      expectedStep: _lengthOf(
        predicted.x - previous.x,
        predicted.y - previous.y,
      ),
      deviationShare: current.frame - previous.frame > maximumShortGapFrames
          ? maximumGapDeviationShare
          : maximumDeviationShare,
    );
  }

  static bool _isWithinDeviation(
    FlightChainPoint current, {
    required double predictedX,
    required double predictedY,
    required double expectedStep,
    double deviationShare = maximumDeviationShare,
  }) =>
      _lengthOf(current.x - predictedX, current.y - predictedY) <=
      math.max(deviationFloorPixels, deviationShare * expectedStep);

  static double _lengthOf(double x, double y) => math.sqrt(x * x + y * y);
}
