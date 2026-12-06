import 'dart:math' as math;

import 'ball_flight_tracker.dart';

/// 이어 간 하강 끝 정리 (#233): 원본 추적 범위 뒤 점에서 공을 놓친 끝부터 버림
/// 조건 2개: 등속 외삽 위치에서 max(잡음 하한, 예상 이동) 넘게 벗어남 / 내려오던 공의 하강 속도가 직전보다 크게 줄어듦
/// (긴 놓침 뒤 나무·전깃줄 봉우리에 붙은 끝, 떨어지는 공은 중력으로 빨라지기만 함)
/// 좌표: 그 프레임 화면 px (정렬 좌표는 카메라 따라가기 흔들림이 섞임), 원본 범위 점은 판정하지 않음
abstract final class FlightContinuationTailTrimmer {
  // 최근 속도를 재는 점 간격 (직전 점과 이만큼 앞 점)
  static const int velocityPointSpan = 3;
  // 등속 외삽 이탈 잡음 하한 (원본 px)
  static const double deviationFloorPixels = 16;
  // 하강 멈춤 판정을 시작하는 최근 하강 속도 (원본 px/프레임): 정점 근처 느린 공·흔들림 제외
  static const double minimumDescentPixelsPerFrame = 2;
  // 최근 하강 속도 대비 허용 최소 하강 비율
  static const double minimumDescentShare = 0.4;

  /// 연쇄(프레임순) + 점 > 그 프레임 화면 px > fromFrame 뒤에서 공을 놓친 첫 점 앞까지
  static List<FlightChainPoint> trim(
    List<FlightChainPoint> chain, {
    required int fromFrame,
    required ({double x, double y}) Function(FlightChainPoint point)
    framePixelOf,
  }) {
    for (int index = velocityPointSpan + 1; index < chain.length; index++) {
      if (chain[index].frame <= fromFrame) continue;
      if (_isLostBall(chain, index, framePixelOf)) {
        return chain.sublist(0, index);
      }
    }
    return chain;
  }

  /// index 점이 등속 외삽에서 벗어났거나 하강이 멈췄는지
  static bool _isLostBall(
    List<FlightChainPoint> chain,
    int index,
    ({double x, double y}) Function(FlightChainPoint point) framePixelOf,
  ) {
    final FlightChainPoint start = chain[index - 1 - velocityPointSpan];
    final FlightChainPoint previous = chain[index - 1];
    final FlightChainPoint current = chain[index];
    final int spanFrames = previous.frame - start.frame;
    final int gapFrames = current.frame - previous.frame;
    if (spanFrames <= 0 || gapFrames <= 0) return false;
    final ({double x, double y}) startPixel = framePixelOf(start);
    final ({double x, double y}) previousPixel = framePixelOf(previous);
    final ({double x, double y}) currentPixel = framePixelOf(current);
    final double velocityX = (previousPixel.x - startPixel.x) / spanFrames;
    final double velocityY = (previousPixel.y - startPixel.y) / spanFrames;
    // 등속 외삽 (직전 점 + 최근 속도 x 프레임 차)
    final double deviation = _lengthOf(
      currentPixel.x - (previousPixel.x + velocityX * gapFrames),
      currentPixel.y - (previousPixel.y + velocityY * gapFrames),
    );
    final double allowedDeviation = math.max(
      deviationFloorPixels,
      _lengthOf(velocityX, velocityY) * gapFrames,
    );
    if (deviation > allowedDeviation) return true;
    // 하강 멈춤 (최근 하강이 판정 하한 이상일 때만)
    if (velocityY < minimumDescentPixelsPerFrame) return false;
    final double stepDescent = (currentPixel.y - previousPixel.y) / gapFrames;
    return stepDescent < minimumDescentShare * velocityY;
  }

  static double _lengthOf(double x, double y) => math.sqrt(x * x + y * y);
}
