import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 거르기 칩: 선택 시 밝은 바탕 + 어두운 글자, 아니면 옅은 바탕 + 테두리
class BsFilterChip extends StatelessWidget {
  const BsFilterChip({
    super.key,
    required this.label,
    this.icon,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = isSelected
        ? BsColors.onSelected
        : BsColors.textPrimary;
    return BsPressable(
      semanticLabel: label,
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.fast,
        curve: BsMotion.curve,
        height: BsSizes.compactPillHeight,
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.lg),
        decoration: BoxDecoration(
          color: isSelected ? BsColors.selectedFill : BsColors.tileFill,
          borderRadius: BorderRadius.circular(BsRadius.pill),
          border: Border.all(
            color: isSelected ? BsColors.transparent : BsColors.glassBorder,
            width: BsSizes.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              const SizedBox(width: BsSpacing.xs),
            ],
            AnimatedDefaultTextStyle(
              duration: BsMotion.fast,
              style: BsTypography.label.copyWith(color: foreground),
              child: Text(label, maxLines: 1),
            ),
          ],
        ),
      ),
    );
  }
}
