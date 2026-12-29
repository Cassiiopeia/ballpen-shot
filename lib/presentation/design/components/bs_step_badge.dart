import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';
import 'bs_swap_transition.dart';

/// 누를 때마다 단계가 넘어가는 배지: 글자 + 단계 점(지금 단계만 길게 늘어남)
/// 켠 단계는 흰 바탕, 끈 단계(0)는 영상 판 색 + 선. 누름 높이 44
class BsStepBadge extends StatelessWidget {
  const BsStepBadge({
    super.key,
    required this.label,
    required this.stepCount,
    required this.step,
    required this.onPressed,
  });

  final String label;
  final int stepCount;
  // 0: 끔
  final int step;
  final VoidCallback onPressed;

  static const double _height = 32;
  static const double _dotSize = 5;
  static const double _activeDotWidth = 14;

  @override
  Widget build(BuildContext context) {
    final bool isOn = step > 0;
    final Color foreground = isOn ? BsColors.onAccent : BsColors.textPrimary;
    final Duration duration = BsMotion.resolve(context, BsMotion.slow);
    return BsPressable(
      semanticLabel: label,
      onPressed: onPressed,
      child: SizedBox(
        height: BsSizes.touchTarget,
        child: Center(
          widthFactor: 1,
          child: AnimatedContainer(
            duration: duration,
            curve: BsMotion.spring,
            height: _height,
            padding: const EdgeInsets.symmetric(horizontal: BsSpacing.md),
            decoration: BoxDecoration(
              color: isOn ? BsColors.accent : BsColors.card,
              borderRadius: BorderRadius.circular(BsRadius.pill),
              border: Border.all(color: isOn ? BsColors.accent : BsColors.line),
            ),
            child: AnimatedSize(
              duration: duration,
              curve: BsMotion.spring,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // 누를 때마다 새 단계 글자(배속 숫자)가 올라오며 바뀜
                  BsSwapTransition(
                    child: Text(
                      label,
                      key: ValueKey<String>(label),
                      maxLines: 1,
                      style: BsTypography.label.copyWith(color: foreground),
                    ),
                  ),
                  const SizedBox(width: BsSpacing.sm),
                  for (int index = 0; index < stepCount; index++)
                    AnimatedContainer(
                      duration: duration,
                      curve: BsMotion.spring,
                      width: index == step ? _activeDotWidth : _dotSize,
                      height: _dotSize,
                      margin: const EdgeInsets.only(left: BsSpacing.xxs),
                      decoration: BoxDecoration(
                        color: foreground.withValues(
                          alpha: index == step ? 1 : 0.35,
                        ),
                        borderRadius: BorderRadius.circular(BsRadius.pill),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
