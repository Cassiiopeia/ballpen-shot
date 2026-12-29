import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 완성된 선 위를 한 번 지나가는 빛: 출발점 > 착지점, 선은 그대로 둠
class LineSheenPainter extends CustomPainter {
  LineSheenPainter({required this.curve, required this.cycle})
    : super(repaint: cycle);

  final TrajectoryCurve curve;
  // 한 주기 진행 (0~1): 앞 구간만 빛이 지나가고 나머지는 쉼
  final Animation<double> cycle;

  // 주기 중 빛이 지나가는 몫, 빛 자국 길이(선 길이 비율), 조각 수
  static const double _passShare = 0.2;
  static const double _tailShare = 0.22;
  static const int _segments = 20;
  // 화면 폭 대비 빛 굵기·번짐
  static const double _widthFraction = 0.012;
  static const double _blurFraction = 0.006;

  @override
  void paint(Canvas canvas, Size size) {
    if (cycle.value <= 0 || cycle.value >= _passShare) return;
    final double head = cycle.value / _passShare * (1 + _tailShare);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * _widthFraction
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        size.width * _blurFraction,
      );
    Offset? previous;
    for (int index = 0; index <= _segments; index++) {
      final double share = index / _segments;
      final double at = head - _tailShare * (1 - share);
      final Offset? point = at < 0 || at > 1
          ? null
          : curve.positionAt(TrajectoryPainter.previewFlightDuration * at);
      final Offset? next = point?.scale(size.width, size.height);
      if (previous != null && next != null) {
        // 앞머리로 갈수록 밝음
        paint.color = BsColors.lightSweep.withValues(
          alpha: BsColors.lightSweep.a * share,
        );
        canvas.drawLine(previous, next, paint);
      }
      previous = next;
    }
  }

  @override
  bool shouldRepaint(LineSheenPainter oldDelegate) =>
      oldDelegate.curve != curve || oldDelegate.cycle != cycle;
}
