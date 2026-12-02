import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 속도 잔상: 머리의 화면상 속도 > 머리 뒤 밝은 구간 길이
/// 길이 = 속도 * 잔상 시간, 캔버스 폭 대비 상한
abstract final class TrajectoryStreak {
  // 잔상이 담는 직전 시간 (초): soft, strong
  static const double _softTrailSeconds = 0.14;
  static const double _strongTrailSeconds = 0.26;

  // 길이 상한 (캔버스 폭 대비 배율): soft, strong
  static const double _softMaximumLengthRatio = 0.16;
  static const double _strongMaximumLengthRatio = 0.3;

  /// 잔상 길이 상한 (논리 픽셀), off는 0
  static double maximumLengthPixels(
    TrajectoryEffectLevel level,
    double canvasWidthPixels,
  ) => switch (level) {
    TrajectoryEffectLevel.off => 0,
    TrajectoryEffectLevel.soft => canvasWidthPixels * _softMaximumLengthRatio,
    TrajectoryEffectLevel.strong =>
      canvasWidthPixels * _strongMaximumLengthRatio,
  };

  /// 화면상 속도(논리 픽셀/초) > 잔상 길이(논리 픽셀), 상한 적용
  static double lengthPixels({
    required TrajectoryEffectLevel level,
    required double speedPixelsPerSecond,
    required double canvasWidthPixels,
  }) {
    final trailSeconds = switch (level) {
      TrajectoryEffectLevel.off => 0.0,
      TrajectoryEffectLevel.soft => _softTrailSeconds,
      TrajectoryEffectLevel.strong => _strongTrailSeconds,
    };
    return math.min(
      math.max(0, speedPixelsPerSecond) * trailSeconds,
      maximumLengthPixels(level, canvasWidthPixels),
    );
  }
}
