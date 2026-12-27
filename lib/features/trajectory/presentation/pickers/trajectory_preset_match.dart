import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 선 모양 줄에서 고른 것으로 보일 프리셋 id (#1005)
/// 그대로 같은 것 > 색만 다른 것(하나뿐이거나 마지막에 고른 것) > 무료는 투어 > 없음
String? findShownPresetId(
  TrajectoryStyle style, {
  required bool hasAllLineStyles,
  String? pickedPresetId,
}) {
  final List<String> sameLooks = <String>[
    for (final TrajectoryPreset preset in trajectoryPresets)
      if (preset.isSameLook(style)) preset.id,
  ];
  final List<String> matches = sameLooks.isNotEmpty
      ? sameLooks
      : <String>[
          for (final TrajectoryPreset preset in trajectoryPresets)
            if (_isSameExceptColor(preset, style)) preset.id,
        ];
  if (matches.contains(pickedPresetId)) return pickedPresetId;
  if (matches.length == 1) return matches.single;
  return hasAllLineStyles ? null : trajectoryPresets.first.id;
}

/// 프리셋에 지금 색만 입힌 모양 > 지금 모양
bool _isSameExceptColor(TrajectoryPreset preset, TrajectoryStyle style) =>
    TrajectoryPreset(
      id: preset.id,
      style: TrajectoryStyleOptions.withColor(
        preset.style,
        style.color,
        BsColors.trajectoryPalette,
      ),
    ).isSameLook(style);
