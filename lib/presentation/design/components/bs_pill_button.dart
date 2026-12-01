import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 알약 버튼: 주 버튼은 강조색 채움, 보조 버튼은 유리색 + 테두리
class BsPillButton extends StatelessWidget {
  const BsPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.isPrimary = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = isPrimary
        ? BsColors.onAccent
        : BsColors.textPrimary;
    return BsPressable(
      semanticLabel: label,
      onPressed: onPressed,
      child: Container(
        height: BsSizes.pillButtonHeight,
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xl),
        decoration: BoxDecoration(
          color: isPrimary ? BsColors.accent : BsColors.glassFill,
          borderRadius: BorderRadius.circular(BsRadius.pill),
          border: Border.all(
            color: isPrimary ? BsColors.transparent : BsColors.glassBorder,
            width: BsSizes.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              const SizedBox(width: BsSpacing.sm),
            ],
            Text(
              label,
              maxLines: 1,
              style: BsTypography.body.copyWith(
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
