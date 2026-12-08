import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 땅에 붙은 표식 그림: 타석 고리, 타깃 5종(고리·과녁·깃발·핀·십자)
/// 땅 위 모양은 세로를 눌러 납작하게(원근), 흰 선 아래 어두운 외곽선을 깔아 밝은 장면에서도 구분
/// unit: 영상 기준 폭 390일 때 1인 길이 (크기 %·원근 배율 포함), 땅에서 표식 꼭대기까지 높이는 targetHeightOf
class SceneMarkerShapePainter {
  // 땅 위 모양 세로 / 가로 (눌린 정도)
  static const double _groundAspectRatio = 0.32;
  // 선 굵기, 외곽선 굵기 (unit 배)
  static const double _strokeWidthUnits = 2.2;
  static const double _outlineWidthUnits = 1.2;
  // 선 굵기 하한 (픽셀, 작은 영상에서도 보이게)
  static const double _minimumStrokeWidthPixels = 1;

  // 모양별 크기 (unit 배): 가로 반지름, 깃대 높이, 깃발 폭·높이, 핀 머리 높이·반지름, 핀 속 점
  static const double _teeRadiusUnits = 20;
  static const double _ringRadiusUnits = 22;
  static const List<double> _bullseyeRadiusUnits = <double>[24, 16, 8];
  static const double _flagBaseRadiusUnits = 12;
  static const double _flagPoleHeightUnits = 44;
  static const double _flagWidthUnits = 20;
  static const double _flagHeightUnits = 12;
  static const double _pinHeadHeightUnits = 30;
  static const double _pinHeadRadiusUnits = 9;
  static const double _pinDotRadiusUnits = 3.5;
  static const double _pinShadowRadiusUnits = 7;
  static const double _crossRadiusUnits = 18;

  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = BsColors.sceneMarkerStroke;
  final Paint _outlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = BsColors.sceneMarkerOutline;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;

  /// 타깃 모양이 땅에서 올라오는 높이 (draw 반환값과 같음, 라벨·수치 자리 계산)
  static double targetHeightOf(
    TargetMarkerShape shape,
    double unit,
  ) => switch (shape) {
    TargetMarkerShape.none => 0,
    TargetMarkerShape.ring => _ringRadiusUnits * unit * _groundAspectRatio,
    TargetMarkerShape.bullseye =>
      _bullseyeRadiusUnits.first * unit * _groundAspectRatio,
    TargetMarkerShape.flag => _flagPoleHeightUnits * unit,
    TargetMarkerShape.pin => (_pinHeadHeightUnits + _pinHeadRadiusUnits) * unit,
    TargetMarkerShape.cross => _crossRadiusUnits * unit * _groundAspectRatio,
  };

  /// 타석: 출발점 발밑 납작한 고리
  void drawTee(Canvas canvas, Offset ground, double unit) {
    _drawGroundRing(canvas, ground, _teeRadiusUnits * unit, unit);
  }

  /// 타깃 모양 하나 (없음이면 그리지 않음)
  void drawTarget(
    Canvas canvas,
    TargetMarkerShape shape,
    Offset ground,
    double unit,
  ) {
    _setStrokeWidths(unit);
    switch (shape) {
      case TargetMarkerShape.none:
        return;
      case TargetMarkerShape.ring:
        _drawGroundRing(canvas, ground, _ringRadiusUnits * unit, unit);
      case TargetMarkerShape.bullseye:
        _drawBullseye(canvas, ground, unit);
      case TargetMarkerShape.flag:
        _drawFlag(canvas, ground, unit);
      case TargetMarkerShape.pin:
        _drawPin(canvas, ground, unit);
      case TargetMarkerShape.cross:
        _drawCross(canvas, ground, unit);
    }
  }

  /// 과녁: 바깥부터 빨강·흰색·빨강 납작한 원 겹침
  void _drawBullseye(Canvas canvas, Offset ground, double unit) {
    for (final (int ringIndex, double radiusUnits)
        in _bullseyeRadiusUnits.indexed) {
      final Rect ellipse = _groundEllipse(ground, radiusUnits * unit);
      canvas.drawOval(ellipse, _outlinePaint);
      _fillPaint.color = ringIndex.isEven
          ? BsColors.sceneMarkerAccent
          : BsColors.sceneMarkerStroke;
      canvas.drawOval(ellipse, _fillPaint);
    }
  }

  /// 깃발: 땅 고리 + 깃대 + 깃대 꼭대기 빨간 삼각 깃발
  void _drawFlag(Canvas canvas, Offset ground, double unit) {
    _drawGroundRing(canvas, ground, _flagBaseRadiusUnits * unit, unit);
    final Offset poleTop = ground.translate(0, -_flagPoleHeightUnits * unit);
    _drawOutlinedLine(canvas, ground, poleTop);
    final Path flag = Path()
      ..moveTo(poleTop.dx, poleTop.dy)
      ..lineTo(
        poleTop.dx + _flagWidthUnits * unit,
        poleTop.dy + _flagHeightUnits * unit / 2,
      )
      ..lineTo(poleTop.dx, poleTop.dy + _flagHeightUnits * unit)
      ..close();
    _drawOutlinedFill(canvas, flag, BsColors.sceneMarkerAccent);
  }

  /// 핀: 땅 그림자 + 끝이 땅에 닿는 빨간 물방울 + 흰 속 점
  void _drawPin(Canvas canvas, Offset ground, double unit) {
    _fillPaint.color = BsColors.sceneMarkerShadow;
    canvas.drawOval(
      _groundEllipse(ground, _pinShadowRadiusUnits * unit),
      _fillPaint,
    );
    final double headRadius = _pinHeadRadiusUnits * unit;
    final Offset headCenter = ground.translate(0, -_pinHeadHeightUnits * unit);
    // 땅 끝에서 머리 원에 그은 접선 두 점 (원 중심에서 땅 쪽 방향과 이루는 각)
    final double tangentAngle = math.acos(
      headRadius / (ground - headCenter).distance,
    );
    final Path pin = Path()
      ..moveTo(ground.dx, ground.dy)
      ..arcTo(
        Rect.fromCircle(center: headCenter, radius: headRadius),
        math.pi / 2 + tangentAngle,
        math.pi * 2 - tangentAngle * 2,
        false,
      )
      ..close();
    _drawOutlinedFill(canvas, pin, BsColors.sceneMarkerAccent);
    _fillPaint.color = BsColors.sceneMarkerStroke;
    canvas.drawCircle(headCenter, _pinDotRadiusUnits * unit, _fillPaint);
  }

  /// 십자: 땅 위 납작한 X
  void _drawCross(Canvas canvas, Offset ground, double unit) {
    final double halfWidth = _crossRadiusUnits * unit;
    final double halfDepth = halfWidth * _groundAspectRatio;
    _drawOutlinedLine(
      canvas,
      ground.translate(-halfWidth, -halfDepth),
      ground.translate(halfWidth, halfDepth),
    );
    _drawOutlinedLine(
      canvas,
      ground.translate(-halfWidth, halfDepth),
      ground.translate(halfWidth, -halfDepth),
    );
  }

  void _drawGroundRing(
    Canvas canvas,
    Offset ground,
    double radiusPixels,
    double unit,
  ) {
    _setStrokeWidths(unit);
    final Rect ellipse = _groundEllipse(ground, radiusPixels);
    canvas
      ..drawOval(ellipse, _outlinePaint)
      ..drawOval(ellipse, _strokePaint);
  }

  void _drawOutlinedLine(Canvas canvas, Offset from, Offset to) {
    canvas
      ..drawLine(from, to, _outlinePaint)
      ..drawLine(from, to, _strokePaint);
  }

  /// 채운 도형 + 어두운 외곽선
  void _drawOutlinedFill(Canvas canvas, Path shape, Color fillColor) {
    canvas.drawPath(shape, _outlinePaint);
    _fillPaint.color = fillColor;
    canvas.drawPath(shape, _fillPaint);
  }

  void _setStrokeWidths(double unit) {
    final double strokeWidth = math.max(
      _minimumStrokeWidthPixels,
      _strokeWidthUnits * unit,
    );
    _strokePaint.strokeWidth = strokeWidth;
    _outlinePaint.strokeWidth = strokeWidth + _outlineWidthUnits * unit * 2;
  }

  static Rect _groundEllipse(Offset ground, double radiusPixels) =>
      Rect.fromCenter(
        center: ground,
        width: radiusPixels * 2,
        height: radiusPixels * 2 * _groundAspectRatio,
      );
}
