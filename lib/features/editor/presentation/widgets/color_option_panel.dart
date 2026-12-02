import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 색상 탭: 색 견본 10개(2줄) > 그라데이션 켬·끔
/// 색을 바꾸면 중계 2색(정점 색)은 해제
class ColorOptionPanel extends ConsumerWidget {
  const ColorOptionPanel({super.key});

  static const String _gradientLabel = '그라데이션';
  // 견본 한 줄 개수
  static const int _swatchesPerRow = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EditorOptionPanelScroll(
      children: <Widget>[
        _buildSwatchRows(ref),
        EditorOptionPair(first: _buildGradientField()),
      ],
    );
  }

  Widget _buildSwatchRows(WidgetRef ref) {
    final Color selectedColor = ref.watch(
      editorProvider.select((EditorState state) => state.style.color),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    const List<Color> palette = BsColors.trajectoryPalette;
    Widget buildRow(int startIndex) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (
            int colorIndex = startIndex;
            colorIndex < startIndex + _swatchesPerRow;
            colorIndex++
          )
            BsColorSwatch(
              color: palette[colorIndex],
              semanticLabel: BsColors.trajectoryPaletteNames[colorIndex],
              isSelected: palette[colorIndex] == selectedColor,
              onPressed: () => editorNotifier.updateStyle(
                (TrajectoryStyle style) => TrajectoryStyleOptions.withColor(
                  style,
                  palette[colorIndex],
                  palette,
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      children: <Widget>[
        buildRow(0),
        const SizedBox(height: BsSpacing.xs),
        buildRow(_swatchesPerRow),
      ],
    );
  }

  Widget _buildGradientField() {
    return EditorStyleOptionField<bool>(
      label: _gradientLabel,
      options: EditorStyleOptionField.toggleOptions(),
      valueOf: (TrajectoryStyle style) => style.gradientEndColor != null,
      // 이미 그 상태면 그대로, 다르면 켬 <-> 끔 전환
      withValue: (TrajectoryStyle style, bool isEnabled) =>
          (style.gradientEndColor != null) == isEnabled
          ? style
          : TrajectoryStyleOptions.withGradientToggled(
              style,
              BsColors.trajectoryPalette,
            ),
    );
  }
}
