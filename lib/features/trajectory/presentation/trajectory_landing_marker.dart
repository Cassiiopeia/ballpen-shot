import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 착지 자리 표시 (#177, #326, #764): 선 끝에 바닥에 누운 흰 고리와 가운데 점, 움직임 없음
/// 착지 효과 '자리 표시'를 고른 때만 그림 (어두운 외곽선으로 밝은 배경에서도 구분)
class TrajectoryLandingMarker {
  // 고리 가로 반지름: 선 굵기 대비 배율, 최소(논리 픽셀), 납작함(세로/가로, 바닥 원근)
  static const double _radiusRatio = 1.5;
  static const double _minimumRadiusPixels = 5;
  static const double _flatnessRatio = 0.45;
  // 고리 굵기, 외곽선 굵기, 가운데 점 반지름 (선 굵기 대비 배율)
  static const double _ringWidthRatio = 0.35;
  static const double _outlineWidthRatio = 0.6;
  static const double _dotRadiusRatio = 0.35;
  final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _outlinePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _dotPaint = Paint();

  /// 착지 자리 고리와 점
  void draw(
    Canvas canvas, {
    required Offset center,
    required double strokeWidthPixels,
  }) {
    final double radius = math.max(
      _minimumRadiusPixels,
      strokeWidthPixels * _radiusRatio,
    );
    final double ringWidth = math.max(1, strokeWidthPixels * _ringWidthRatio);
    _drawRing(canvas, center, radius, ringWidth);
    _dotPaint.color = BsColors.landingMarker;
    canvas.drawOval(
      _groundOval(center, strokeWidthPixels * _dotRadiusRatio),
      _dotPaint,
    );
  }

  /// 외곽선 > 흰 고리
  void _drawRing(
    Canvas canvas,
    Offset center,
    double radius,
    double ringWidth,
  ) {
    _outlinePaint
      ..color = BsColors.handleOutline
      ..strokeWidth = ringWidth * (1 + _outlineWidthRatio / _ringWidthRatio);
    _ringPaint
      ..color = BsColors.landingMarker
      ..strokeWidth = ringWidth;
    final Rect oval = _groundOval(center, radius);
    canvas
      ..drawOval(oval, _outlinePaint)
      ..drawOval(oval, _ringPaint);
  }

  static Rect _groundOval(Offset center, double radius) => Rect.fromCenter(
    center: center,
    width: radius * 2,
    height: radius * 2 * _flatnessRatio,
  );
}
