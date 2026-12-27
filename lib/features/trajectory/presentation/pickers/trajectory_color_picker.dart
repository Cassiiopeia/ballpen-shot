import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 색 견본 (화면과 무관): 현재 값(여러 값이 섞였으면 null) > 고른 색, 색은 무료에서도 자유
class TrajectoryColorPicker extends StatelessWidget {
  const TrajectoryColorPicker({
    super.key,
    required this.selectedColor,
    required this.onPicked,
  });

  static const int _columnCount = 5;

  final Color? selectedColor;
  final ValueChanged<Color> onPicked;

  @override
  Widget build(BuildContext context) {
    final List<String> colorNames = BsColors.toTrajectoryPaletteNames(
      AppLocalizations.of(context),
    );
    // 늘 5개씩 두 줄, 판 폭에 고르게 (#1005)
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (
          int start = 0;
          start < BsColors.trajectoryPalette.length;
          start += _columnCount
        )
          Row(
            children: <Widget>[
              for (int index = start; index < start + _columnCount; index++)
                Expanded(
                  child: Center(
                    child: BsColorSwatch(
                      color: BsColors.trajectoryPalette[index],
                      semanticLabel: colorNames[index],
                      isSelected:
                          selectedColor == BsColors.trajectoryPalette[index],
                      onPressed: () =>
                          onPicked(BsColors.trajectoryPalette[index]),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
