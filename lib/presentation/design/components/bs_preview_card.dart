import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 큰 미리보기 카드: 그림 위에 이름, 선택 시 흰 고리 (프리셋 고르기용)
class BsPreviewCard extends StatelessWidget {
  const BsPreviewCard({
    super.key,
    required this.label,
    required this.preview,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final Widget preview;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.curve,
        width: BsSizes.presetCardWidth,
        height: BsSizes.presetCardHeight,
        decoration: BoxDecoration(
          color: BsColors.raised,
          borderRadius: BorderRadius.circular(BsRadius.inner),
          border: Border.all(
            color: isSelected ? BsColors.selectionRing : BsColors.transparent,
            width: BsSizes.selectionMarkStrokeWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BsRadius.inner),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              preview,
              Positioned(
                left: BsSpacing.sm,
                bottom: BsSpacing.sm - BsSpacing.xxs,
                child: Text(
                  label,
                  maxLines: 1,
                  style: BsTypography.caption.copyWith(
                    color: isSelected
                        ? BsColors.textPrimary
                        : BsColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
