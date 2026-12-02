import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';
import 'bs_pressable.dart';

/// 아이콘 버튼: 44 원형, 유리 바탕 선택 가능, 켜진 상태는 강조색 아이콘
class BsIconButton extends StatelessWidget {
  const BsIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.hasGlassBackground = true,
    this.isSelected,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool hasGlassBackground;
  // null: 켜고 끄는 개념이 없는 버튼
  final bool? isSelected;

  @override
  Widget build(BuildContext context) {
    final Widget iconBox = SizedBox.square(
      dimension: BsSizes.iconButton,
      child: Icon(
        icon,
        size: BsSizes.icon,
        color: isSelected ?? false ? BsColors.accent : BsColors.textPrimary,
      ),
    );
    return BsPressable(
      semanticLabel: semanticLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: hasGlassBackground ? _buildGlassCircle(iconBox) : iconBox,
    );
  }

  Widget _buildGlassCircle(Widget iconBox) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: BsSizes.glassBlurSigma,
          sigmaY: BsSizes.glassBlurSigma,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: BsColors.glassFill,
            shape: BoxShape.circle,
            border: Border.all(
              color: BsColors.glassBorder,
              width: BsSizes.borderWidth,
            ),
          ),
          child: iconBox,
        ),
      ),
    );
  }
}
