import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 자르기 가위 버튼: 원형 44 자리에 상태 셋 (전체: 어두운 원, 자동: 노란 바탕, 직접: 노란 테두리)
/// 자른 상태면 아래에 상태 알약
class BsScissorButton extends StatelessWidget {
  const BsScissorButton({
    super.key,
    required this.semanticLabel,
    required this.stateLabel,
    required this.isFilled,
    required this.onPressed,
  });

  // null: 자르지 않음 (알약 없음)
  final String? stateLabel;
  // true: 노란 바탕 (stateLabel만 있고 false면 노란 테두리)
  final bool isFilled;
  final String semanticLabel;
  final VoidCallback onPressed;

  // 알약이 원 아래로 걸치는 높이
  static const double _labelOverlap = 9;

  @override
  Widget build(BuildContext context) {
    final bool isTrimmed = stateLabel != null;
    final Duration duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : BsMotion.normal;
    return BsPressable(
      semanticLabel: semanticLabel,
      semanticValue: stateLabel,
      isSelected: isTrimmed,
      onPressed: onPressed,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedContainer(
            duration: duration,
            width: BsSizes.iconButton,
            height: BsSizes.iconButton,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isFilled ? BsColors.filmRange : BsColors.card,
              border: Border.all(
                color: isTrimmed ? BsColors.filmRange : BsColors.separatorLine,
              ),
            ),
            child: Icon(
              Icons.content_cut_rounded,
              size: BsSizes.icon,
              color: isFilled
                  ? BsColors.background
                  : isTrimmed
                  ? BsColors.filmRange
                  : BsColors.textPrimary,
            ),
          ),
          Positioned(
            bottom: -_labelOverlap,
            child: AnimatedScale(
              scale: isTrimmed ? 1 : 0,
              duration: duration,
              curve: BsMotion.spring,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  color: BsColors.textPrimary,
                  shape: StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
                  child: Text(
                    stateLabel ?? '',
                    style: BsTypography.meta.copyWith(
                      color: BsColors.background,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
