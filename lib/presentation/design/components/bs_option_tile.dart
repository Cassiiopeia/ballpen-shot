import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 옵션 띠 타일: 그림(preview 우선, 없으면 icon) > 라벨 > 현재 값, 선택 시 밝은 바탕
class BsOptionTile extends StatelessWidget {
  const BsOptionTile({
    super.key,
    required this.label,
    this.valueLabel,
    this.icon,
    this.preview,
    required this.isSelected,
    required this.onPressed,
  });

  // preview 그림 폭
  static const double _previewWidth = 72;
  // 선택 바탕 위 보조 글자 불투명도
  static const double _valueLabelOpacity = 0.64;

  final String label;
  final String? valueLabel;
  final IconData? icon;
  final Widget? preview;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      semanticValue: valueLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.normal,
        curve: BsMotion.curve,
        height: BsSizes.optionTileHeight,
        constraints: const BoxConstraints(minWidth: BsSizes.optionTileHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.sm,
          vertical: BsSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: isSelected ? BsColors.selectedFill : BsColors.tileFill,
          borderRadius: BorderRadius.circular(BsRadius.md),
          border: Border.all(
            color: BsColors.glassBorder,
            width: BsSizes.borderWidth,
          ),
        ),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(
            end: isSelected ? BsColors.onSelected : BsColors.textPrimary,
          ),
          duration: BsMotion.normal,
          curve: BsMotion.curve,
          builder: (BuildContext context, Color? foreground, _) {
            return _buildContent(foreground ?? BsColors.textPrimary);
          },
        ),
      ),
    );
  }

  Widget _buildContent(Color foreground) {
    final Widget? preview = this.preview;
    final IconData? icon = this.icon;
    final String? valueLabel = this.valueLabel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (preview != null)
          Expanded(
            child: SizedBox(width: _previewWidth, child: preview),
          )
        else if (icon != null)
          Icon(icon, size: BsSizes.icon, color: foreground),
        if (preview != null || icon != null)
          const SizedBox(height: BsSpacing.xs),
        Text(
          label,
          maxLines: 1,
          style: BsTypography.label.copyWith(color: foreground),
        ),
        if (valueLabel != null)
          Text(
            valueLabel,
            maxLines: 1,
            style: BsTypography.caption.copyWith(
              color: foreground.withValues(alpha: _valueLabelOpacity),
            ),
          ),
      ],
    );
  }
}
