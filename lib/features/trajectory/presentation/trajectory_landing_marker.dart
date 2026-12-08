import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 착지 자리 표시 (#177, #326): 끝이 착지인 선의 끝에 작은 흰 원, 관측·예측 공통 (어두운 외곽선으로 밝은 배경에서도 구분)
class TrajectoryLandingMarker {
  // 원 반지름: 선 굵기 대비 배율, 최소(논리 픽셀)
  static const double _radiusRatio = 0.9;
  static const double _minimumRadiusPixels = 3;
  // 원 테두리 굵기, 외곽선 굵기 (선 굵기 대비 배율)
  static const double _ringWidthRatio = 0.35;
  static const double _outlineWidthRatio = 0.6;

  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = BsColors.landingMarker;
  final Paint _outlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = BsColors.handleOutline;

  /// 착지 위치에 원 그리기 (strokeWidthPixels: 화면 기준 선 굵기)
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
    _outlinePaint.strokeWidth =
        ringWidth + math.max(1, strokeWidthPixels * _outlineWidthRatio);
    _ringPaint.strokeWidth = ringWidth;
    canvas
      ..drawCircle(center, radius, _outlinePaint)
      ..drawCircle(center, radius, _ringPaint);
  }
}
