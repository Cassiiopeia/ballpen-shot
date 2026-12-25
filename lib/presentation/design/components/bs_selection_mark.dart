import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 선택 표시: 고르기 전 빈 고리, 고르면 강조색 원 + 체크
class BsSelectionMark extends StatelessWidget {
  const BsSelectionMark({super.key, required this.isSelected});

  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: BsMotion.resolve(context, BsMotion.fast),
      curve: BsMotion.curve,
      width: BsSizes.selectionMark,
      height: BsSizes.selectionMark,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? BsColors.accent : BsColors.scrim,
        border: Border.all(
          color: isSelected ? BsColors.accent : BsColors.selectionRing,
          width: BsSizes.selectionMarkStrokeWidth,
        ),
      ),
      child: AnimatedScale(
        scale: isSelected ? 1 : 0,
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.spring,
        child: const Icon(
          Icons.check_rounded,
          size: BsSizes.selectionMark - BsSizes.selectionMarkStrokeWidth * 4,
          color: BsColors.onAccent,
        ),
      ),
    );
  }
}
