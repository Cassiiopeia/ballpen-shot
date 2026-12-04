import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 얇은 진행 막대: 흐린 바탕 줄 + 채움 (값이 바뀌면 부드럽게 따라감)
/// progress null: 바탕 줄만 (차례 대기), isDanger: 위험 색 채움 (실패)
class BsLinearProgress extends StatelessWidget {
  const BsLinearProgress({
    super.key,
    required this.progress,
    this.isDanger = false,
  });

  // 0..1
  final double? progress;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final BorderRadius barRadius = BorderRadius.circular(BsRadius.pill);
    return SizedBox(
      height: BsSizes.progressBarThickness,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.trackInactive,
          borderRadius: barRadius,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: (progress ?? 0).clamp(0.0, 1.0)),
          duration: BsMotion.resolve(context, BsMotion.slow),
          curve: BsMotion.curve,
          builder: (BuildContext context, double animatedValue, _) =>
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: animatedValue,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isDanger ? BsColors.danger : BsColors.trackActive,
                    borderRadius: barRadius,
                  ),
                ),
              ),
        ),
      ),
    );
  }
}
