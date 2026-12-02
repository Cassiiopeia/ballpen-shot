import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 유리 패널: 배경 블러 > 반투명 채움 > 얇은 밝은 테두리
class BsGlassPanel extends StatelessWidget {
  const BsGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.radius = BsRadius.xl,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: BsSizes.glassBlurSigma,
          sigmaY: BsSizes.glassBlurSigma,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: BsColors.glassFill,
            borderRadius: borderRadius,
            border: Border.all(
              color: BsColors.glassBorder,
              width: BsSizes.borderWidth,
            ),
          ),
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      ),
    );
  }
}
