import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';

/// 초점 괄호: 정사각형 네 모서리만 (ㄱㄴ), 가운데 비움 > 점 손잡이·확대경 조준 공통 (#362)
/// 어두운 외곽선을 먼저 깔아 밝은 하늘·어두운 숲 모두에서 구분
void paintBsFocusBrackets(
  Canvas canvas, {
  required Offset center,
  required double halfExtent,
  required double armLength,
  Color color = BsColors.selectionRing,
  double strokeWidth = BsSizes.focusBracketWidth,
  double outlineWidth = BsSizes.handleOutlineWidth,
}) {
  final Path brackets = Path();
  for (final Offset corner in const <Offset>[
    Offset(-1, -1),
    Offset(1, -1),
    Offset(1, 1),
    Offset(-1, 1),
  ]) {
    final Offset vertex = center + corner * halfExtent;
    brackets
      ..moveTo(vertex.dx - corner.dx * armLength, vertex.dy)
      ..lineTo(vertex.dx, vertex.dy)
      ..lineTo(vertex.dx, vertex.dy - corner.dy * armLength);
  }
  final Paint paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    // 옅은 괄호는 외곽선도 같은 비율로 옅게
    ..color = BsColors.handleOutline.withValues(
      alpha: BsColors.handleOutline.a * color.a,
    )
    ..strokeWidth = strokeWidth + outlineWidth * 2;
  canvas.drawPath(brackets, paint);
  canvas.drawPath(
    brackets,
    paint
      ..color = color
      ..strokeWidth = strokeWidth,
  );
}
