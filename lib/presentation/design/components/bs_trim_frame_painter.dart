import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import 'bs_film_zoom.dart';

/// 자르기 필름 위 그림: 밖 어둡게 > 노란 테두리·양 끝 손잡이(화살표) > 흰 재생 선
class BsTrimFramePainter extends CustomPainter {
  const BsTrimFramePainter({
    required this.viewport,
    required this.range,
    required this.progress,
  });

  final BsFilmViewport viewport;
  final (double, double) range;
  final double progress;

  // 위아래 테두리 굵기, 화살표 크기(가로 절반·세로 절반)와 선 굵기
  static const double _borderHeight = 3;
  static const double _chevronHalfWidth = 2.5;
  static const double _chevronHalfHeight = 6;
  static const double _chevronStrokeWidth = 2;

  static final Paint _framePaint = Paint()..color = BsColors.filmRange;
  static final Paint _scrimPaint = Paint()..color = BsColors.filmTrimScrim;
  static final Paint _playheadPaint = Paint()..color = BsColors.textPrimary;
  static final Paint _chevronPaint = Paint()
    ..color = BsColors.background
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = _chevronStrokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    double toX(double position) => viewport.left + position * viewport.width;
    const double handleWidth = BsSizes.trimHandleWidth;
    const double top = (BsSizes.touchTarget - BsSizes.zoomedFilmHeight) / 2;
    const double bottom = top + BsSizes.zoomedFilmHeight;
    final double left = toX(range.$1);
    final double right = toX(range.$2);
    canvas
      ..drawRect(Rect.fromLTRB(toX(0), top, left, bottom), _scrimPaint)
      ..drawRect(Rect.fromLTRB(right, top, toX(1), bottom), _scrimPaint)
      ..drawRect(
        Rect.fromLTRB(left, top, right, top + _borderHeight),
        _framePaint,
      )
      ..drawRect(
        Rect.fromLTRB(left, bottom - _borderHeight, right, bottom),
        _framePaint,
      );
    const Radius radius = Radius.circular(BsRadius.sm / 2);
    canvas
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          left - handleWidth,
          top,
          left,
          bottom,
          topLeft: radius,
          bottomLeft: radius,
        ),
        _framePaint,
      )
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          right,
          top,
          right + handleWidth,
          bottom,
          topRight: radius,
          bottomRight: radius,
        ),
        _framePaint,
      );
    _paintChevron(canvas, Offset(left - handleWidth / 2, size.height / 2), -1);
    _paintChevron(canvas, Offset(right + handleWidth / 2, size.height / 2), 1);
    final double playheadX = toX(progress.clamp(range.$1, range.$2));
    canvas.drawRect(
      Rect.fromLTWH(
        playheadX - BsSizes.filmPlayheadWidth / 2,
        0,
        BsSizes.filmPlayheadWidth,
        size.height,
      ),
      _playheadPaint,
    );
  }

  /// direction: -1 왼쪽 화살표, 1 오른쪽 화살표
  void _paintChevron(Canvas canvas, Offset center, int direction) {
    final double tipX = center.dx + _chevronHalfWidth * direction;
    final double tailX = center.dx - _chevronHalfWidth * direction;
    canvas.drawPath(
      Path()
        ..moveTo(tailX, center.dy - _chevronHalfHeight)
        ..lineTo(tipX, center.dy)
        ..lineTo(tailX, center.dy + _chevronHalfHeight),
      _chevronPaint,
    );
  }

  @override
  bool shouldRepaint(BsTrimFramePainter oldDelegate) =>
      oldDelegate.viewport != viewport ||
      oldDelegate.range != range ||
      oldDelegate.progress != progress;
}
