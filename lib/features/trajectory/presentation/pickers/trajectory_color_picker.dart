import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 색 견본 (화면과 무관): 현재 값(여러 값이 섞였으면 null) > 고른 색, 색은 무료에서도 자유
class TrajectoryColorPicker extends StatelessWidget {
  const TrajectoryColorPicker({
    super.key,
    required this.selectedColor,
    required this.onPicked,
  });

  final Color? selectedColor;
  final ValueChanged<Color> onPicked;

  @override
  Widget build(BuildContext context) {
    final List<String> colorNames = BsColors.toTrajectoryPaletteNames(
      AppLocalizations.of(context),
    );
    return Wrap(
      spacing: BsSpacing.md,
      runSpacing: BsSpacing.xxs,
      children: <Widget>[
        for (final (int index, Color color)
            in BsColors.trajectoryPalette.indexed)
          BsColorSwatch(
            color: color,
            semanticLabel: colorNames[index],
            isSelected: selectedColor == color,
            onPressed: () => onPicked(color),
          ),
      ],
    );
  }
}
