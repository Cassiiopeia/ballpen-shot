import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/components/bs_label_fit.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 색상 탭: 색 견본 10개(5개씩 2줄) 옆에 그라데이션 켬·끔, 폭이 모자라면 그라데이션을 견본 아래 줄로
/// 견본 누름 폭: 48 로 한 줄에 안 들어가면 44 (360 폭에서 옵션 시트가 높아져 영상이 줄지 않게)
/// 색을 바꾸면 중계 2색(정점 색)은 해제
class ColorOptionPanel extends ConsumerWidget {
  const ColorOptionPanel({super.key});

  // 견본 한 줄 개수
  static const int _swatchesPerRow = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EditorOptionPanelScroll(
      children: <Widget>[
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double gradientFieldWidth = _measureGradientFieldWidth(
              context,
            );
            double spareWidthWith(double swatchWidth) =>
                constraints.maxWidth -
                swatchWidth * _swatchesPerRow -
                BsSpacing.md -
                gradientFieldWidth;
            final double swatchWidth = spareWidthWith(BsSizes.touchTarget) >= 0
                ? BsSizes.touchTarget
                : BsSizes.narrowSwatchWidth;
            final double spareWidth = spareWidthWith(swatchWidth);
            if (spareWidth < 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildSwatchRows(ref),
                  const SizedBox(height: BsSpacing.sm),
                  EditorOptionPair(
                    first: _buildGradientField(AppLocalizations.of(context)),
                  ),
                ],
              );
            }
            // 견본 사이 틈은 남는 폭만큼 (최대 sm), 나머지 폭은 그라데이션 칸
            final double swatchGap = math.min(
              spareWidth / (_swatchesPerRow - 1),
              BsSpacing.sm,
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _buildSwatchRows(
                  ref,
                  swatchGap: swatchGap,
                  swatchWidth: swatchWidth,
                ),
                const SizedBox(width: BsSpacing.md),
                Expanded(
                  child: _buildGradientField(AppLocalizations.of(context)),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// 그라데이션 칸 필요 폭: 이름 + PRO 표식이 줄지 않고 들어가는 폭 (최소 폭 이상)
  double _measureGradientFieldWidth(BuildContext context) {
    final double labelWidth = BsLabelFit.measureWidth(
      context,
      AppLocalizations.of(context).editorGradient,
      BsTypography.caption,
    );
    return math.max(
      BsSizes.gradientFieldMinWidth,
      labelWidth + BsSpacing.xs + BsProMark.toWidth(BsSizes.proMarkSmallHeight),
    );
  }

  /// 견본 2줄: swatchGap이 있으면 그 틈으로 붙여 놓고, 없으면 폭 전체에 고르게 펼침
  Widget _buildSwatchRows(
    WidgetRef ref, {
    double? swatchGap,
    double swatchWidth = BsSizes.touchTarget,
  }) {
    final Color selectedColor = ref.watch(
      editorProvider.select((EditorState state) => state.style.color),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    const List<Color> palette = BsColors.trajectoryPalette;
    final List<String> colorNames = BsColors.toTrajectoryPaletteNames(
      AppLocalizations.of(ref.context),
    );
    Widget buildSwatch(int colorIndex) {
      return BsColorSwatch(
        color: palette[colorIndex],
        semanticLabel: colorNames[colorIndex],
        isSelected: palette[colorIndex] == selectedColor,
        minimumWidth: swatchWidth,
        onPressed: () => editorNotifier.updateStyle(
          (TrajectoryStyle style) => TrajectoryStyleOptions.withColor(
            style,
            palette[colorIndex],
            palette,
          ),
        ),
      );
    }

    Widget buildRow(int startIndex) {
      return Row(
        mainAxisSize: swatchGap == null ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (
            int colorIndex = startIndex;
            colorIndex < startIndex + _swatchesPerRow;
            colorIndex++
          ) ...<Widget>[
            if (swatchGap != null && colorIndex > startIndex)
              SizedBox(width: swatchGap),
            buildSwatch(colorIndex),
          ],
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        buildRow(0),
        const SizedBox(height: BsSpacing.xs),
        buildRow(_swatchesPerRow),
      ],
    );
  }

  Widget _buildGradientField(AppLocalizations texts) {
    return EditorStyleOptionField<bool>(
      label: texts.editorGradient,
      options: EditorStyleOptionField.toggleOptions(texts),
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
