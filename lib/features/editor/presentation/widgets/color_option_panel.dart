import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 색상 패널: 그라데이션 켜기·끄기 + 색 견본 10개
class ColorOptionPanel extends ConsumerWidget {
  const ColorOptionPanel({super.key});

  static const String _gradientLabel = '그라데이션';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (Color selectedColor, bool hasGradient) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.style.color, state.style.gradientEndColor != null),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    const List<Color> palette = BsColors.trajectoryPalette;
    return EditorOptionRow(
      isScrollable: true,
      children: <Widget>[
        BsOptionTile(
          label: _gradientLabel,
          valueLabel: TrajectoryStyleOptions.toToggleLabel(hasGradient),
          icon: Icons.gradient_rounded,
          isSelected: hasGradient,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) =>
                TrajectoryStyleOptions.withGradientToggled(style, palette),
          ),
        ),
        for (final (int colorIndex, Color color) in palette.indexed)
          BsColorSwatch(
            color: color,
            semanticLabel: BsColors.trajectoryPaletteNames[colorIndex],
            isSelected: color == selectedColor,
            onPressed: () => editorNotifier.updateStyle(
              (TrajectoryStyle style) =>
                  TrajectoryStyleOptions.withColor(style, color, palette),
            ),
          ),
      ],
    );
  }
}
