import 'dart:math' as math;

import 'flight_sharp_turn_check.dart';

/// 비행 연쇄 물리 검사 (#668): 솟자마자 떨어지는 움직임(티, 잔디 조각) > 화면에 그릴 점 없음
/// 좌표: 카메라 흔들림을 맞춘 기준 프레임 px. 길이 기준은 화면 짧은 변 비율
abstract final class FlightPlausibilityCheck {
  // 되돌아온 비율 하한, 상승 하한·상한, 지속 시간 상한(초)
  // (상승이 더 낮은 것은 내리막 너머로 멀어지는 실제 공일 수 있어 제외)
  static const double fallBackMinimumRatio = 0.6;
  static const double fallBackMinimumRiseRatio = 0.08;
  static const double fallBackMaximumRiseRatio = 0.25;
  static const double fallBackMaximumSeconds = 1.0;

  /// 연쇄(프레임순)가 조금 솟았다가 곧바로 출발 높이 근처로 떨어지는지
  static bool isQuickFallBack(
    List<FramePixelPoint> chain, {
    required double framesPerSecond,
    required int shortSidePixels,
  }) {
    if (chain.length < 3 || framesPerSecond <= 0) return false;
    final double highest = chain.map((point) => point.y).reduce(math.min);
    final double rise = chain.first.y - highest;
    return rise >= fallBackMinimumRiseRatio * shortSidePixels &&
        rise < fallBackMaximumRiseRatio * shortSidePixels &&
        chain.last.y - highest >= fallBackMinimumRatio * rise &&
        (chain.last.frame - chain.first.frame) / framesPerSecond <
            fallBackMaximumSeconds;
  }
}
