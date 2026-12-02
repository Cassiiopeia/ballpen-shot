import 'dart:math' as math;
import 'dart:ui';

/// 공 표식: 스타일 색 후광 > 음영이 있는 흰 공 > 얇은 색 테두리
/// 원근 배율은 캔버스 확대로 적용, 필터와 셰이더는 선 굵기가 바뀔 때만 갱신
class TrajectoryBallMarker {
  // 공 반지름: 선 굵기 대비 배율, 최소(논리 픽셀), 원근 적용 후 최소(논리 픽셀)
  static const double _radiusRatio = 0.85;
  static const double _minimumRadiusPixels = 3;
  static const double _minimumDepthRadiusPixels = 2.2;

  // 후광: 반지름, 블러 sigma (공 반지름 대비 배율), 불투명도
  static const double _haloRadiusRatio = 1.9;
  static const double _haloSigmaRatio = 0.95;
  static const double _haloOpacity = 0.8;

  // 테두리 굵기 (공 반지름 대비 배율), 불투명도
  static const double _rimWidthRatio = 0.14;
  static const double _rimOpacity = 0.85;

  // 음영: 밝은 점 위치(왼쪽 위), 번지는 반지름 (공 반지름 대비 배율)
  static const double _highlightOffsetRatio = -0.35;
  static const double _shadeRadiusRatio = 1.5;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _shade = Color.from(
    alpha: 1,
    red: 0.8,
    green: 0.83,
    blue: 0.88,
  );

  final Paint _haloPaint = Paint();
  final Paint _fillPaint = Paint();
  final Paint _rimPaint = Paint()..style = PaintingStyle.stroke;

  double _preparedInkWidthPixels = -1;
  double _radiusPixels = _minimumRadiusPixels;

  /// 머리 위치에 공 그리기. depthFactor는 원근 굵기 배율(0..1), color는 머리 위치 색
  void draw(
    Canvas canvas, {
    required Offset center,
    required double inkWidthPixels,
    required double depthFactor,
    required Color color,
  }) {
    _prepare(inkWidthPixels);
    final scale = math.max(
      depthFactor,
      math.min(1.0, _minimumDepthRadiusPixels / _radiusPixels),
    );
    _haloPaint.color = color.withValues(alpha: _haloOpacity);
    _rimPaint.color = color.withValues(alpha: _rimOpacity);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(scale)
      ..drawCircle(Offset.zero, _radiusPixels * _haloRadiusRatio, _haloPaint)
      ..drawCircle(Offset.zero, _radiusPixels, _fillPaint)
      ..drawCircle(Offset.zero, _radiusPixels, _rimPaint)
      ..restore();
  }

  /// 선 굵기 > 공 반지름, 후광 블러, 음영 셰이더 (굵기 변경 시에만)
  void _prepare(double inkWidthPixels) {
    if (inkWidthPixels == _preparedInkWidthPixels) {
      return;
    }
    _preparedInkWidthPixels = inkWidthPixels;
    _radiusPixels = math.max(
      _minimumRadiusPixels,
      inkWidthPixels * _radiusRatio,
    );
    _haloPaint.maskFilter = MaskFilter.blur(
      BlurStyle.normal,
      _radiusPixels * _haloSigmaRatio,
    );
    _fillPaint.shader = Gradient.radial(
      Offset(
        _radiusPixels * _highlightOffsetRatio,
        _radiusPixels * _highlightOffsetRatio,
      ),
      _radiusPixels * _shadeRadiusRatio,
      const <Color>[_white, _shade],
    );
    _rimPaint.strokeWidth = _radiusPixels * _rimWidthRatio;
  }
}
