import 'package:flutter/widgets.dart';

import '../tokens/bs_typography.dart';

/// 눈금 옆 번호 글자 그리기 (스크러버·눈금자 공통): 눈금 오른쪽에 세로 가운데 맞춤
abstract final class BsMarkerLabel {
  // 눈금과 글자 사이 간격
  static const double gap = 3;

  /// markerRightEdge: 눈금 오른쪽 끝 x, centerY: 눈금 세로 가운데
  static void paint(
    Canvas canvas, {
    required String text,
    required double markerRightEdge,
    required double centerY,
    required Color color,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: BsTypography.caption.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(markerRightEdge + gap, centerY - painter.height / 2),
    );
  }
}
