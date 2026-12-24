import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 옛 프리셋이 함께 켜던 착지 효과 끄기 (#764): 색인 형식 3 이하를 읽을 때 한 번
/// 옛 프리셋 모양 그대로인 저장본만 (사용자가 따로 고친 것은 그대로)
abstract final class LegacyPresetLandingEffect {
  // 프리셋 id > 그때 함께 켜던 착지 효과
  static const Map<String, TrajectoryLandingEffect> _effectByPresetId =
      <String, TrajectoryLandingEffect>{
        'pro_broadcast': TrajectoryLandingEffect.ripple,
        'spark': TrajectoryLandingEffect.burst,
        'aurora': TrajectoryLandingEffect.ripple,
        'dot': TrajectoryLandingEffect.ripple,
        'gold_line': TrajectoryLandingEffect.burst,
      };

  static TrajectoryStyle turnOff(TrajectoryStyle style) {
    for (final TrajectoryPreset preset in trajectoryPresets) {
      final TrajectoryLandingEffect? oldEffect = _effectByPresetId[preset.id];
      if (oldEffect == null) continue;
      final TrajectoryStyle oldLook = preset.style.copyWith(
        landingEffect: oldEffect,
        isFadeOutEnabled: style.isFadeOutEnabled,
      );
      if (oldLook == style) {
        return style.copyWith(landingEffect: TrajectoryLandingEffect.none);
      }
    }
    return style;
  }
}
