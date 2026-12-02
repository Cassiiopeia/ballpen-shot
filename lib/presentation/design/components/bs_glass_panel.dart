import 'package:flutter/widgets.dart';

import '../tokens/bs_glass.dart';
import '../tokens/bs_radius.dart';
import 'bs_glass_surface.dart';

/// 유리 패널: BsGlassSurface + 안쪽 여백
class BsGlassPanel extends StatelessWidget {
  const BsGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.radius = BsRadius.xl,
    this.style = BsGlassStyle.dark,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final BsGlassStyle style;

  @override
  Widget build(BuildContext context) {
    return BsGlassSurface(
      radius: radius,
      style: style,
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
  }
}
