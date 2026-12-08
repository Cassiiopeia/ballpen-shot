import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 필름 가운데 고정 재생 위치 선 (필름 위아래로 조금 넘침, Stack 안에서 씀)
class BsFilmPlayhead extends StatelessWidget {
  const BsFilmPlayhead({super.key, required this.left, required this.top});

  final double left;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: BsSizes.filmPlayheadWidth,
      height: BsSizes.filmHeight + BsSpacing.sm,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.accent,
          borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
        ),
      ),
    );
  }
}

/// 재생 위치 선 위 시각 알약 (Stack 안에서 씀)
class BsFilmTimeLabel extends StatelessWidget {
  const BsFilmTimeLabel({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: Center(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: BsColors.accent,
            borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
            child: Text(
              label,
              maxLines: 1,
              style: BsTypography.caption.copyWith(
                color: BsColors.onAccent,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
