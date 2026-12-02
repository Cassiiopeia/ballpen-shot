import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glass.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 알약 버튼: 주 버튼은 강조색 채움, 삭제 버튼은 경고색 채움, 보조 버튼은 유리색 + 테두리
class BsPillButton extends StatelessWidget {
  const BsPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
    this.isCompact = false,
    this.isExpanded = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isDestructive;
  // 낮은 높이 + 작은 글자 (위 줄, 머리 줄용)
  final bool isCompact;
  // 부모 폭을 가득 채움 (대화상자 하단 버튼 쌍)
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final bool isFilled = isPrimary || isDestructive;
    final Color foreground = isDestructive
        ? BsColors.onDanger
        : (isPrimary ? BsColors.onAccent : BsColors.textPrimary);
    final Color fill = isDestructive
        ? BsColors.danger
        : (isPrimary ? BsColors.accent : BsGlassStyle.dark.fillBottomColor);
    final TextStyle labelStyle = isCompact
        ? BsTypography.label
        : BsTypography.body;
    return BsPressable(
      semanticLabel: label,
      onPressed: onPressed,
      child: Container(
        height: isCompact
            ? BsSizes.compactPillHeight
            : BsSizes.pillButtonHeight,
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? BsSpacing.lg : BsSpacing.xl,
        ),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(BsRadius.pill),
          border: Border.all(
            color: isFilled ? BsColors.transparent : BsColors.glassBorder,
            width: BsSizes.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              SizedBox(width: isCompact ? BsSpacing.xs : BsSpacing.sm),
            ],
            Text(
              label,
              maxLines: 1,
              style: labelStyle.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
