import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 도구 줄 버튼: 60x60 유리 버튼, 아이콘 위 라벨 아래, 선택 시 밝은 바탕
class BsToolButton extends StatelessWidget {
  const BsToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(BsRadius.lg);
    return BsPressable(
      semanticLabel: label,
      isSelected: isSelected,
      onPressed: onPressed,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: BsSizes.glassBlurSigma,
            sigmaY: BsSizes.glassBlurSigma,
          ),
          child: AnimatedContainer(
            duration: BsMotion.normal,
            curve: BsMotion.curve,
            width: BsSizes.toolButton,
            height: BsSizes.toolButton,
            decoration: BoxDecoration(
              color: isSelected ? BsColors.selectedFill : BsColors.glassFill,
              borderRadius: borderRadius,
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
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(icon, size: BsSizes.icon, color: foreground),
                    const SizedBox(height: BsSpacing.xxs),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BsTypography.caption.copyWith(color: foreground),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
