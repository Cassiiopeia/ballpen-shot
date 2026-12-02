import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 도구 줄 버튼: 60x60 단색 면, 아이콘 위 라벨 아래, 선택 시 흰 글자 + 가는 흰 고리 + glow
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
    final Color foreground = isSelected
        ? BsColors.textPrimary
        : BsColors.textSecondary;
    return BsPressable(
      semanticLabel: label,
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.normal,
        curve: BsMotion.curve,
        width: BsSizes.toolButton,
        height: BsSizes.toolButton,
        decoration: BoxDecoration(
          color: BsColors.surfaceRaised,
          borderRadius: BorderRadius.circular(BsRadius.lg),
          border: Border.all(
            color: isSelected
                ? BsColors.selectionRingSoft
                : BsColors.separatorLine,
            width: BsSizes.borderWidth,
          ),
          boxShadow: isSelected ? BsGlow.selectionRing : const <BoxShadow>[],
        ),
        child: Column(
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
        ),
      ),
    );
  }
}
