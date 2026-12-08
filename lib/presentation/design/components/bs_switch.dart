import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 토글 그림 (누름은 감싼 줄이 처리): 켜짐 강조색 + 검은 손잡이, 꺼짐 안쪽 판 색 + 흰 손잡이
class BsSwitch extends StatelessWidget {
  const BsSwitch({super.key, required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final Duration duration = BsMotion.resolve(context, BsMotion.normal);
    return AnimatedContainer(
      duration: duration,
      curve: BsMotion.curve,
      width: BsSizes.switchWidth,
      height: BsSizes.switchHeight,
      padding: const EdgeInsets.all(BsSizes.switchThumbInset),
      decoration: BoxDecoration(
        color: isOn ? BsColors.accent : BsColors.raised,
        borderRadius: BorderRadius.circular(BsRadius.pill),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: BsMotion.spring,
        alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: duration,
          width: BsSizes.switchHeight - BsSizes.switchThumbInset * 2,
          height: BsSizes.switchHeight - BsSizes.switchThumbInset * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isOn ? BsColors.onAccent : BsColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
