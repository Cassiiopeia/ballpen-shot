import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// PRO 표식: 선 팔레트 색이 이어지는 얇은 알약 + PRO (설정 카드, 잠긴 자리, 이용 중, 구매 화면이 같이 씀)
class BsProMark extends StatelessWidget {
  const BsProMark({super.key, this.height = BsSizes.proMarkHeight});

  static const String label = 'PRO';
  // 알약 폭 : 높이
  static const double _widthRatio = 1.9;

  final double height;

  /// 표식 높이 > 알약 폭
  static double toWidth(double height) => height * _widthRatio;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: CustomPaint(
        painter: const _ProMarkOutlinePainter(),
        child: SizedBox(
          width: toWidth(height),
          height: height,
          // 글자 크기 설정과 무관하게 알약 안에 맞춤
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: height * 0.28,
              vertical: height * 0.18,
            ),
            child: const FittedBox(
              child: Text(label, style: BsTypography.label),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProMarkOutlinePainter extends CustomPainter {
  const _ProMarkOutlinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = (Offset.zero & size).deflate(
      BsSizes.proMarkStrokeWidth / 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(BsRadius.pill)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = BsSizes.proMarkStrokeWidth
        ..shader = const LinearGradient(
          colors: BsColors.proMarkStroke,
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_ProMarkOutlinePainter oldDelegate) => false;
}
