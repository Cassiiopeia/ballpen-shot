import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 원근: 경로 진행률(0..1) > 굵기 배율, 불투명도 (멀어질수록 가늘고 옅게)
/// 굵기 배율 = 1 / (1 + 거리 증가율 * 진행률): 처음에 빨리 줄고 뒤로 갈수록 완만
abstract final class TrajectoryDepth {
  // 끝 지점 거리 증가율 (출발 거리 대비 늘어난 배수): soft, strong
  static const double _softDistanceGain = 0.8;
  static const double _strongDistanceGain = 2.0;

  // 끝 지점 불투명도: soft, strong
  static const double _softEndOpacity = 0.86;
  static const double _strongEndOpacity = 0.68;

  // 하한: 굵기 배율, 불투명도 (끝이 사라지지 않는 값)
  static const double minimumWidthFactor = 0.3;
  static const double minimumOpacity = 0.6;

  /// 진행률 > 굵기 배율 (출발 1, 단조 감소, 하한 minimumWidthFactor)
  static double widthFactorAt(
    TrajectoryEffectLevel level,
    double pathProgress,
  ) {
    final distanceGain = _distanceGainOf(level);
    if (distanceGain == 0) {
      return 1;
    }
    final widthFactor = 1 / (1 + distanceGain * pathProgress.clamp(0.0, 1.0));
    return math.max(minimumWidthFactor, widthFactor);
  }

  /// 진행률 > 불투명도 (출발 1, 굵기 배율과 같은 곡선으로 끝 지점 불투명도까지)
  static double opacityAt(TrajectoryEffectLevel level, double pathProgress) {
    final distanceGain = _distanceGainOf(level);
    if (distanceGain == 0) {
      return 1;
    }
    final endWidthFactor = 1 / (1 + distanceGain);
    final widthFactor = 1 / (1 + distanceGain * pathProgress.clamp(0.0, 1.0));
    final shrunkRatio = (1 - widthFactor) / (1 - endWidthFactor);
    final endOpacity = level == TrajectoryEffectLevel.strong
        ? _strongEndOpacity
        : _softEndOpacity;
    return math.max(minimumOpacity, 1 - (1 - endOpacity) * shrunkRatio);
  }

  static double _distanceGainOf(TrajectoryEffectLevel level) => switch (level) {
    TrajectoryEffectLevel.off => 0,
    TrajectoryEffectLevel.soft => _softDistanceGain,
    TrajectoryEffectLevel.strong => _strongDistanceGain,
  };
}
