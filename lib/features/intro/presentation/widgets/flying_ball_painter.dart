import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 선 앞머리의 공: 흰 점과 옅은 번짐 (position 은 칸 비율, radiusFraction 은 폭 비율)
class FlyingBallPainter extends CustomPainter {
  const FlyingBallPainter({
    required this.position,
    required this.radiusFraction,
  });

  final Offset position;
  final double radiusFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = position.scale(size.width, size.height);
    final double radius = size.width * radiusFraction;
    canvas
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = BsColors.lightSweep
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius),
      )
      ..drawCircle(center, radius, Paint()..color = BsColors.textPrimary);
  }

  @override
  bool shouldRepaint(FlyingBallPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.radiusFraction != radiusFraction;
}
