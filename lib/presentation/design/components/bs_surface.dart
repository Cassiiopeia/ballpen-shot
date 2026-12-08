import 'package:flutter/widgets.dart';

import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';

/// 단색 면: 채움 + (원형 버튼만) 옅은 선 + 선택적 빛 번짐 (판·알약의 면 단일 원본)
/// 모양은 둥근 사각형 또는 원, 선 색이 투명이면 선 없음과 같음
class BsSurface extends StatelessWidget {
  const BsSurface({
    super.key,
    required this.child,
    this.radius = BsRadius.card,
    this.isCircle = false,
    this.style = BsSurfaceStyle.panel,
    this.glow = const <BoxShadow>[],
  });

  final Widget child;
  final double radius;
  final bool isCircle;
  final BsSurfaceStyle style;
  final List<BoxShadow> glow;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.fillColor,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(radius),
        border: Border.all(
          color: style.borderColor,
          width: BsSizes.borderWidth,
        ),
        boxShadow: glow,
      ),
      child: isCircle
          ? ClipOval(child: child)
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: child,
            ),
    );
  }
}
