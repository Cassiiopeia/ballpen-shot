import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 착지 자리 표시 (#177, #326, #646): 끝이 착지인 선의 끝에 바닥에 누운 흰 고리와 가운데 점
/// 등장: 큰 고리가 조여 들며 자리를 잡고, 옅은 고리 하나가 한 번 퍼짐 (어두운 외곽선으로 밝은 배경에서도 구분)
class TrajectoryLandingMarker {
  // 고리 가로 반지름: 선 굵기 대비 배율, 최소(논리 픽셀), 납작함(세로/가로, 바닥 원근)
  static const double _radiusRatio = 1.5;
  static const double _minimumRadiusPixels = 5;
  static const double _flatnessRatio = 0.45;
  // 고리 굵기, 외곽선 굵기, 가운데 점 반지름 (선 굵기 대비 배율)
  static const double _ringWidthRatio = 0.35;
  static const double _outlineWidthRatio = 0.6;
  static const double _dotRadiusRatio = 0.35;
  // 조여 들기: 진행률 구간, 시작 크기(최종 대비), 시작 불투명도
  static const double _settleEndProgress = 0.55;
  static const double _settleStartScale = 2.4;
  static const double _settleStartOpacity = 0.5;
  // 퍼지는 고리: 끝 크기(최종 대비), 시작 불투명도
  static const double _pulseEndScale = 3.2;
  static const double _pulseStartOpacity = 0.7;

  final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _outlinePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _dotPaint = Paint();

  /// 착지 자리 1프레임 (progress 0..1: 등장 진행률, 1이면 자리 잡은 모양)
  void draw(
    Canvas canvas, {
    required Offset center,
    required double strokeWidthPixels,
    required double progress,
    required bool isPulseShown,
  }) {
    final double radius = math.max(
      _minimumRadiusPixels,
      strokeWidthPixels * _radiusRatio,
    );
    final double ringWidth = math.max(1, strokeWidthPixels * _ringWidthRatio);
    final double settle = math.min(1, progress / _settleEndProgress);
    final double settleEased = 1 - math.pow(1 - settle, 3).toDouble();
    final double opacity =
        _settleStartOpacity + (1 - _settleStartOpacity) * settleEased;
    final double scale =
        _settleStartScale - (_settleStartScale - 1) * settleEased;
    _drawRing(canvas, center, radius * scale, ringWidth, opacity);
    _dotPaint.color = BsColors.landingMarker.withValues(alpha: settleEased);
    canvas.drawOval(
      _groundOval(center, strokeWidthPixels * _dotRadiusRatio),
      _dotPaint,
    );
    if (!isPulseShown || progress >= 1) return;
    final double pulseEased = 1 - (1 - progress) * (1 - progress);
    _drawRing(
      canvas,
      center,
      radius * (1 + (_pulseEndScale - 1) * pulseEased),
      ringWidth,
      _pulseStartOpacity * (1 - progress),
    );
  }

  /// 외곽선 > 흰 고리
  void _drawRing(
    Canvas canvas,
    Offset center,
    double radius,
    double ringWidth,
    double opacity,
  ) {
    _outlinePaint
      ..color = BsColors.handleOutline.withValues(
        alpha: BsColors.handleOutline.a * opacity,
      )
      ..strokeWidth = ringWidth * (1 + _outlineWidthRatio / _ringWidthRatio);
    _ringPaint
      ..color = BsColors.landingMarker.withValues(alpha: opacity)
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
