import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 지금 선 색 막대: 단색·그라데이션·2색 (색 원에 없는 모양도 무엇이 골라졌는지 보임, #1005)
class TrajectoryCurrentColor extends StatelessWidget {
  const TrajectoryCurrentColor({super.key, required this.style});

  final TrajectoryStyle style;

  @override
  Widget build(BuildContext context) {
    final Color? peak = style.peakColor;
    final List<Color> colors = peak != null
        ? <Color>[style.color, style.color, peak, peak]
        : <Color>[style.color, style.gradientEndColor ?? style.color];
    return ExcludeSemantics(
      child: Container(
        width: BsSizes.currentColorWidth,
        height: BsSizes.currentColorHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(BsRadius.pill),
          gradient: LinearGradient(
            colors: colors,
            stops: peak != null ? const <double>[0, 0.5, 0.5, 1] : null,
          ),
        ),
      ),
    );
  }
}
