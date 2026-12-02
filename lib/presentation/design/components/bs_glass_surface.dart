import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens/bs_glass.dart';
import '../tokens/bs_radius.dart';
import 'bs_glass_edge.dart';

/// 유리 면: 그림자 > 배경 블러 > 그라데이션 채움 > 상단 반사광 + 얇은 테두리
/// 패널·버튼·카드의 유리 표현 단일 원본, 모양은 둥근 사각형 또는 원
class BsGlassSurface extends StatelessWidget {
  const BsGlassSurface({
    super.key,
    required this.child,
    this.radius = BsRadius.xl,
    this.isCircle = false,
    this.hasShadow = true,
    this.style = BsGlassStyle.dark,
  });

  final Widget child;
  final double radius;
  final bool isCircle;
  // 작은 버튼은 그림자 없이 쓰기
  final bool hasShadow;
  final BsGlassStyle style;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    final BoxShape shape = isCircle ? BoxShape.circle : BoxShape.rectangle;
    final BorderRadius? shapeRadius = isCircle ? null : borderRadius;
    final Widget blurredFill = _buildBlurredFill(shape, shapeRadius);
    final Widget glass = isCircle
        ? ClipOval(child: blurredFill)
        : ClipRRect(borderRadius: borderRadius, child: blurredFill);
    if (!hasShadow) return glass;
    // 그림자는 유리 바깥에만 그림 (투명한 유리 아래로 비쳐 탁해지지 않게)
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: IgnorePointer(child: _buildOutsideShadow(shape, shapeRadius)),
        ),
        glass,
      ],
    );
  }

  /// 배경 흐림 > 위아래 색 채움 > 내용 위 반사광·테두리
  Widget _buildBlurredFill(BoxShape shape, BorderRadius? shapeRadius) {
    return BackdropFilter(
      filter: ImageFilter.blur(
        sigmaX: style.blurSigma,
        sigmaY: style.blurSigma,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: shapeRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[style.fillTopColor, style.fillBottomColor],
          ),
        ),
        position: DecorationPosition.background,
        child: DecoratedBox(
          // 상단 반사광 + 테두리는 내용 위에 덧그림
          decoration: buildBsGlassEdgeDecoration(
            style: style,
            shape: shape,
            borderRadius: shapeRadius,
          ),
          position: DecorationPosition.foreground,
          child: child,
        ),
      ),
    );
  }

  /// 면 모양을 뺀 바깥 영역에만 보이는 그림자
  Widget _buildOutsideShadow(BoxShape shape, BorderRadius? shapeRadius) {
    return ClipPath(
      clipper: _OutsideShapeClipper(
        radius: radius,
        isCircle: isCircle,
        marginPixels: style.shadowBlurRadius * 3 + style.shadowOffsetY,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: shapeRadius,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: style.shadowColor,
              blurRadius: style.shadowBlurRadius,
              offset: Offset(0, style.shadowOffsetY),
            ),
          ],
        ),
      ),
    );
  }
}

/// 면의 모양을 뺀 바깥 영역 (그림자만 통과)
class _OutsideShapeClipper extends CustomClipper<Path> {
  const _OutsideShapeClipper({
    required this.radius,
    required this.isCircle,
    required this.marginPixels,
  });

  final double radius;
  final bool isCircle;
  final double marginPixels;

  @override
  Path getClip(Size size) {
    final Rect faceRect = Offset.zero & size;
    final Path facePath = Path()
      ..addRRect(
        isCircle
            ? RRect.fromRectAndRadius(
                faceRect,
                Radius.circular(size.shortestSide / 2),
              )
            : RRect.fromRectAndRadius(faceRect, Radius.circular(radius)),
      );
    final Path outerPath = Path()..addRect(faceRect.inflate(marginPixels));
    return Path.combine(PathOperation.difference, outerPath, facePath);
  }

  @override
  bool shouldReclip(_OutsideShapeClipper oldClipper) =>
      oldClipper.radius != radius ||
      oldClipper.isCircle != isCircle ||
      oldClipper.marginPixels != marginPixels;
}
