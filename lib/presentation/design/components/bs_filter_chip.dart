import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 거르기 칩: 선택 시 흰 글자 + 가는 흰 고리, 아니면 회색 글자 + 구분선 테두리 (채움 없음)
class BsFilterChip extends StatelessWidget {
  const BsFilterChip({
    super.key,
    required this.label,
    this.icon,
    required this.isSelected,
    required this.onPressed,
    this.isExpanded = false,
  });

  final String label;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onPressed;
  // 부모 폭을 가득 채우고 글자는 가운데 (켬·끔 칩을 같은 폭으로 나눌 때)
  final bool isExpanded;

  /// 아이콘 없는 칩이 글자를 줄이지 않는 최소 폭 (글자 + 좌우 여백 + 테두리, 글자 배율 반영)
  static double measureMinimumWidth(String label, TextScaler textScaler) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: label, style: BsTypography.label),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final double width =
        painter.width + (BsSpacing.lg + BsSizes.borderWidth) * 2;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = isSelected
        ? BsColors.textPrimary
        : BsColors.textSecondary;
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
          borderRadius: BorderRadius.circular(BsRadius.pill),
          border: Border.all(
            color: isSelected
                ? BsColors.selectionRingSoft
                : BsColors.separatorLine,
            width: BsSizes.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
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
