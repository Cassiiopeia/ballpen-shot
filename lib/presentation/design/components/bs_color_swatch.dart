import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_pressable.dart';

/// 색 견본: 원형, 선택 시 흰 링이 벌어지고 약한 glow
class BsColorSwatch extends StatelessWidget {
  const BsColorSwatch({
    super.key,
    required this.color,
    required this.semanticLabel,
    required this.isSelected,
    required this.onPressed,
  });

  static const double _ringWidth = 2;

  final Color color;
  final String semanticLabel;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: semanticLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.normal,
        curve: BsMotion.curve,
        width: BsSizes.swatch,
        height: BsSizes.swatch,
        // 링과 색 원 사이 틈
        padding: EdgeInsets.all(isSelected ? BsSpacing.xs : 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? BsColors.selectionRing : BsColors.transparent,
            width: _ringWidth,
          ),
          boxShadow: isSelected ? BsGlow.selectionRing : const <BoxShadow>[],
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: BsColors.separatorLine,
              width: BsSizes.borderWidth,
            ),
          ),
        ),
      ),
    );
  }
}
