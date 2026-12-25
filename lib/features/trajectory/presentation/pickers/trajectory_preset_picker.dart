import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 모양 카드 줄 (화면과 무관): 현재 값(여러 값이 섞였으면 null) > 고른 프리셋
/// 잠긴 카드는 자물쇠, 누르면 onLockedPicked (값은 바꾸지 않음)
class TrajectoryPresetPicker extends StatelessWidget {
  const TrajectoryPresetPicker({
    super.key,
    required this.selectedPresetId,
    required this.onPicked,
    this.hasAllLineStyles = true,
    this.onLockedPicked,
  });

  final String? selectedPresetId;
  final bool hasAllLineStyles;
  final ValueChanged<TrajectoryPreset> onPicked;
  final ValueChanged<TrajectoryPreset>? onLockedPicked;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final TrajectoryPreset preset in trajectoryPresets)
          Padding(
            padding: const EdgeInsets.only(right: BsSpacing.sm),
            child: _buildCard(AppLocalizations.of(context), preset),
          ),
      ],
    );
  }

  Widget _buildCard(AppLocalizations texts, TrajectoryPreset preset) {
    final bool isLocked = !hasAllLineStyles && isLockedPreset(preset);
    return BsPreviewCard(
      label: texts.linePresetName(preset.id),
      cardColor: BsColors.background,
      preview: TrajectoryPresetThumbnail(style: preset.style),
      isSelected: preset.id == selectedPresetId,
      isLocked: isLocked,
      onPressed: () =>
          isLocked ? onLockedPicked?.call(preset) : onPicked(preset),
    );
  }
}
