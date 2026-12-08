import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 사용량 막대 한 칸: 크기와 색
typedef BsUsageSegment = ({int amount, Color color});

/// 나눠 쓰는 양 막대: 칸마다 비율만큼, 0 이 아니면 점 하나는 보임. 값이 생기면 차오름
class BsUsageBar extends StatelessWidget {
  const BsUsageBar({super.key, required this.segments});

  final List<BsUsageSegment> segments;

  @override
  Widget build(BuildContext context) {
    final List<BsUsageSegment> filled = <BsUsageSegment>[
      for (final BsUsageSegment segment in segments)
        if (segment.amount > 0) segment,
    ];
    final int total = filled.fold(
      0,
      (int sum, BsUsageSegment segment) => sum + segment.amount,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.pill),
      child: SizedBox(
        height: BsSizes.usageBarHeight,
        child: ColoredBox(
          color: BsColors.raised,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // 점 크기를 먼저 나눠 주고 남은 폭을 비율로
              final double sharedWidth =
                  constraints.maxWidth -
                  filled.length * BsSizes.usageBarHeight -
                  (filled.length - 1).clamp(0, filled.length) * BsSpacing.xxs;
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: BsMotion.resolve(context, BsMotion.slow),
                curve: BsMotion.curve,
                builder: (BuildContext context, double grown, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final (int index, BsUsageSegment segment)
                        in filled.indexed) ...<Widget>[
                      if (index > 0) const SizedBox(width: BsSpacing.xxs),
                      SizedBox(
                        width:
                            BsSizes.usageBarHeight +
                            sharedWidth * grown * segment.amount / total,
                        child: ColoredBox(color: segment.color),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
