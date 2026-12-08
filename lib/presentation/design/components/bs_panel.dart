import 'package:flutter/widgets.dart';

import '../tokens/bs_radius.dart';
import '../tokens/bs_surface_style.dart';
import 'bs_surface.dart';

/// 판: BsSurface + 안쪽 여백
class BsPanel extends StatelessWidget {
  const BsPanel({
    super.key,
    required this.child,
    this.padding,
    this.radius = BsRadius.card,
    this.style = BsSurfaceStyle.panel,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final BsSurfaceStyle style;

  @override
  Widget build(BuildContext context) {
    return BsSurface(
      radius: radius,
      style: style,
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
  }
}
