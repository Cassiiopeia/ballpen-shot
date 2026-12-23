import 'dart:math' as math;

import 'flight_sharp_turn_check.dart';

/// 비행 연쇄 물리 검사 (#668): 날아가는 공일 수 없는 움직임 > 화면에 그릴 앞쪽 점 수
/// 좌표: 카메라 흔들림을 맞춘 기준 프레임 px. 길이 기준은 화면 짧은 변 비율
abstract final class FlightPlausibilityCheck {
  // 낮고 느린 가로 이동 (옷 무늬, 새): 위로 간 높이 / 가로 폭 상한, 폭 하한, 평균 속도 상한 (초당 짧은 변 배수)
  // (얼굴 정면 촬영의 낮은 타구는 화면 속도가 훨씬 빨라 제외됨)
  static const double flatMaximumRisePerSpan = 0.5;
  static const double flatMinimumSpanRatio = 0.1;
  static const double flatMaximumSpeedRatio = 1.0;
  // 가로로 눕기 시작한 자리: 비교 시간(초), 가로/세로 이동 비, 가로 이동 하한
  static const double flatWindowSeconds = 0.2;
  static const double flatHorizontalDominance = 2;
  static const double flatMinimumStepRatio = 0.03;
  // 앞부분을 남길 최소 상승 (화면 짧은 변 비율)
  static const double keptPrefixMinimumRiseRatio = 0.04;
  // 솟자마자 떨어짐 (티, 잔디 조각): 되돌아온 비율 하한, 상승 하한·상한, 지속 시간 상한(초)
  // (상승이 더 낮은 것은 내리막 너머로 멀어지는 실제 공일 수 있어 제외)
  static const double fallBackMinimumRatio = 0.6;
  static const double fallBackMinimumRiseRatio = 0.08;
  static const double fallBackMaximumRiseRatio = 0.25;
  static const double fallBackMaximumSeconds = 1.0;

  /// 연쇄(프레임순) > 그릴 앞쪽 점 수 (0 = 선 없음, 전체 길이 = 이상 없음)
  static int countPlausiblePoints(
    List<FramePixelPoint> chain, {
    required double framesPerSecond,
    required int shortSidePixels,
  }) {
    if (chain.length < 3 || framesPerSecond <= 0) return chain.length;
    if (_isQuickFallBack(chain, framesPerSecond, shortSidePixels)) return 0;
    if (!_isLowSlowSideways(chain, framesPerSecond, shortSidePixels)) {
      return chain.length;
    }
    return _countPointsBeforeFlattening(
      chain,
      framesPerSecond,
      shortSidePixels,
    );
  }

  /// 낮게 솟고 화면 속도가 느린 가로 이동인지
  static bool _isLowSlowSideways(
    List<FramePixelPoint> chain,
    double framesPerSecond,
    int shortSidePixels,
  ) {
    final Iterable<double> horizontals = chain.map((point) => point.x);
    final double span =
        horizontals.reduce(math.max) - horizontals.reduce(math.min);
    final double seconds =
        (chain.last.frame - chain.first.frame) / framesPerSecond;
    return seconds > 0 &&
        span >= flatMinimumSpanRatio * shortSidePixels &&
        _measureRise(chain) < flatMaximumRisePerSpan * span &&
        span / seconds < flatMaximumSpeedRatio * shortSidePixels;
  }

  /// 조금 솟았다가 곧바로 출발 높이 근처로 떨어지는지
  static bool _isQuickFallBack(
    List<FramePixelPoint> chain,
    double framesPerSecond,
    int shortSidePixels,
  ) {
    final double rise = _measureRise(chain);
    final double fall =
        chain.last.y - chain.map((point) => point.y).reduce(math.min);
    return rise >= fallBackMinimumRiseRatio * shortSidePixels &&
        rise < fallBackMaximumRiseRatio * shortSidePixels &&
        fall >= fallBackMinimumRatio * rise &&
        (chain.last.frame - chain.first.frame) / framesPerSecond <
            fallBackMaximumSeconds;
  }

  /// 가로 이동이 지배적으로 바뀌기 전까지의 점 수 (그 앞이 솟지 않았으면 0)
  static int _countPointsBeforeFlattening(
    List<FramePixelPoint> chain,
    double framesPerSecond,
    int shortSidePixels,
  ) {
    for (int start = 0; start < chain.length; start++) {
      final FramePixelPoint from = chain[start];
      final FramePixelPoint to = chain.firstWhere(
        (point) =>
            (point.frame - from.frame) / framesPerSecond >= flatWindowSeconds,
        orElse: () => chain.last,
      );
      final double horizontal = (to.x - from.x).abs();
      if (horizontal > flatHorizontalDominance * (to.y - from.y).abs() &&
          horizontal >= flatMinimumStepRatio * shortSidePixels) {
        final List<FramePixelPoint> prefix = chain.sublist(0, start + 1);
        final bool isRisingPrefix =
            prefix.length >= 3 &&
            _measureRise(prefix) >=
                keptPrefixMinimumRiseRatio * shortSidePixels;
        return isRisingPrefix ? prefix.length : 0;
      }
    }
    return chain.length;
  }

  /// 첫 점보다 위로 간 최대 거리
  static double _measureRise(List<FramePixelPoint> chain) =>
      chain.first.y - chain.map((point) => point.y).reduce(math.min);
}
