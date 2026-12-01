import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 선 그리기: 그림자 > 글로우 > 본선(질감) > 밝은 심지 > 공 표식
/// 효과는 층(saveLayer) 단위 블러 1회, Paint와 필터는 굵기가 바뀔 때만 갱신
class TrajectoryStrokeRenderer {
  TrajectoryStrokeRenderer(this.style) : _inkBrush = TrajectoryInkBrush(style);

  // 형광펜: 굵기 배율, 불투명도
  static const double _highlighterWidthFactor = 1.8;
  static const double _highlighterOpacity = 0.55;

  // 분필 본선 불투명도, 구멍이 지우는 정도
  static const double _chalkOpacity = 0.92;
  static const double _chalkHoleEraseOpacity = 0.55;

  // 글로우 블러 sigma (선 굵기 대비 배율): 좁은 층(soft 공통), 넓은 층(strong 전용)
  static const double _narrowGlowSigmaRatio = 0.8;
  static const double _wideGlowSigmaRatio = 1.8;

  // 글로우 층에 그리는 선 굵기 배율과 층 불투명도
  static const double _narrowGlowWidthFactor = 1.6;
  static const double _wideGlowWidthFactor = 2.6;
  static const double _softGlowOpacity = 0.8;
  static const double _strongNarrowGlowOpacity = 1.0;
  static const double _strongWideGlowOpacity = 0.85;

  // 밝은 심지 굵기 배율
  static const double _brightCoreWidthFactor = 0.45;

  // 그림자: 불투명도(soft, strong), 아래 이동 거리와 블러 sigma (선 굵기 대비 배율)
  static const double _softShadowOpacity = 0.35;
  static const double _strongShadowOpacity = 0.6;
  static const double _shadowOffsetRatio = 0.5;
  static const double _shadowSigmaRatio = 0.5;

  // 공 표식: 반지름(선 굵기 대비 배율, 최소 논리 픽셀), 테두리와 후광(반지름 대비 배율)
  static const double _ballRadiusRatio = 0.85;
  static const double _minimumBallRadiusPixels = 3;
  static const double _ballBorderWidthRatio = 0.32;
  static const double _ballHaloRadiusRatio = 1.9;
  static const double _ballHaloSigmaRatio = 0.9;
  static const double _ballHaloOpacity = 0.75;

  // 층 경계 여유 (선 굵기 대비 배율, 넓은 글로우와 후광이 잘리지 않는 크기)
  static const double _layerBoundsInflationRatio = 8;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final TrajectoryStyle style;
  final TrajectoryInkBrush _inkBrush;
  final TrajectoryChalkTexture _chalkTexture = TrajectoryChalkTexture();

  final Paint _fadeLayerPaint = Paint();
  final Paint _shadowLayerPaint = Paint();
  final Paint _narrowGlowLayerPaint = Paint()..blendMode = BlendMode.screen;
  final Paint _wideGlowLayerPaint = Paint()..blendMode = BlendMode.screen;
  final Paint _coreLayerPaint = Paint();
  final Paint _chalkHolePaint = Paint()
    ..blendMode = BlendMode.dstOut
    ..strokeCap = StrokeCap.round
    ..color = _white.withValues(alpha: _chalkHoleEraseOpacity);
  final Paint _ballFillPaint = Paint()..color = _white;
  final Paint _ballBorderPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _ballHaloPaint = Paint();

  double _preparedInkWidthPixels = -1;

  bool get _isHighlighter => style.texture == TrajectoryTexture.highlighter;

  bool get _isChalk => style.texture == TrajectoryTexture.chalk;

  /// 보이는 구간 그리기. strokeWidthPixels는 화면 기준 굵기, opacity는 전체 불투명도
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
    required double opacity,
  }) {
    final inkWidthPixels =
        strokeWidthPixels * (_isHighlighter ? _highlighterWidthFactor : 1);
    _preparePaints(inkWidthPixels);
    final layerBounds = visiblePath.bounds.inflate(
      inkWidthPixels * _layerBoundsInflationRatio,
    );

    final hasFadeLayer = opacity < 1;
    if (hasFadeLayer) {
      _fadeLayerPaint.color = _white.withValues(alpha: opacity);
      canvas.saveLayer(layerBounds, _fadeLayerPaint);
    }
    _drawShadow(canvas, visiblePath, layerBounds, inkWidthPixels);
    _drawGlow(canvas, visiblePath, layerBounds, inkWidthPixels);
    _drawCore(canvas, visiblePath, layerBounds, inkWidthPixels);
    if (style.glowLevel == TrajectoryEffectLevel.strong) {
      _inkBrush.draw(
        canvas,
        visiblePath,
        strokeWidthPixels: inkWidthPixels * _brightCoreWidthFactor,
        tone: TrajectoryInkTone.brightCore,
      );
    }
    if (style.hasBallMarker) {
      _drawBallMarker(canvas, visiblePath, inkWidthPixels);
    }
    if (hasFadeLayer) {
      canvas.restore();
    }
  }

  /// 굵기에 따라 달라지는 필터와 Paint 값 갱신 (굵기 변경 시에만)
  void _preparePaints(double inkWidthPixels) {
    if (inkWidthPixels == _preparedInkWidthPixels) {
      return;
    }
    _preparedInkWidthPixels = inkWidthPixels;
    final isStrongGlow = style.glowLevel == TrajectoryEffectLevel.strong;
    final isStrongShadow = style.shadowLevel == TrajectoryEffectLevel.strong;

    _shadowLayerPaint
      ..imageFilter = _blur(inkWidthPixels * _shadowSigmaRatio)
      ..color = _white.withValues(
        alpha: isStrongShadow ? _strongShadowOpacity : _softShadowOpacity,
      );
    _narrowGlowLayerPaint
      ..imageFilter = _blur(inkWidthPixels * _narrowGlowSigmaRatio)
      ..color = _white.withValues(
        alpha: isStrongGlow ? _strongNarrowGlowOpacity : _softGlowOpacity,
      );
    _wideGlowLayerPaint
      ..imageFilter = _blur(inkWidthPixels * _wideGlowSigmaRatio)
      ..color = _white.withValues(alpha: _strongWideGlowOpacity);
    _coreLayerPaint.color = _white.withValues(
      alpha: _isHighlighter ? _highlighterOpacity : _chalkOpacity,
    );
    _chalkHolePaint.strokeWidth = TrajectoryChalkTexture.holeDiameterFor(
      inkWidthPixels,
    );

    final ballRadiusPixels = _ballRadiusFor(inkWidthPixels);
    _ballBorderPaint.strokeWidth = ballRadiusPixels * _ballBorderWidthRatio;
    _ballHaloPaint.maskFilter = MaskFilter.blur(
      BlurStyle.normal,
      ballRadiusPixels * _ballHaloSigmaRatio,
    );
  }

  /// 그림자: 검정 잉크를 아래로 옮겨 블러 층에 그림
  void _drawShadow(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    Rect layerBounds,
    double inkWidthPixels,
  ) {
    if (style.shadowLevel == TrajectoryEffectLevel.off) {
      return;
    }
    canvas
      ..saveLayer(layerBounds, _shadowLayerPaint)
      ..translate(0, inkWidthPixels * _shadowOffsetRatio);
    _inkBrush.draw(
      canvas,
      visiblePath,
      strokeWidthPixels: inkWidthPixels,
      tone: TrajectoryInkTone.shadow,
    );
    canvas.restore();
  }

  /// 글로우: soft 좁은 블러 1층, strong 넓은 블러 > 좁은 블러 2층
  void _drawGlow(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    Rect layerBounds,
    double inkWidthPixels,
  ) {
    if (style.glowLevel == TrajectoryEffectLevel.off) {
      return;
    }
    if (style.glowLevel == TrajectoryEffectLevel.strong) {
      canvas.saveLayer(layerBounds, _wideGlowLayerPaint);
      _inkBrush.draw(
        canvas,
        visiblePath,
        strokeWidthPixels: inkWidthPixels * _wideGlowWidthFactor,
      );
      canvas.restore();
    }
    canvas.saveLayer(layerBounds, _narrowGlowLayerPaint);
    _inkBrush.draw(
      canvas,
      visiblePath,
      strokeWidthPixels: inkWidthPixels * _narrowGlowWidthFactor,
    );
    canvas.restore();
  }

  /// 본선: 질감 불투명도 적용, 분필은 층 안에서 구멍을 지움
  void _drawCore(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    Rect layerBounds,
    double inkWidthPixels,
  ) {
    final isTranslucent = _isHighlighter || _isChalk;
    if (!isTranslucent || _inkBrush.isUniform) {
      _inkBrush.draw(
        canvas,
        visiblePath,
        strokeWidthPixels: inkWidthPixels,
        opacity: _isHighlighter ? _highlighterOpacity : 1,
      );
      return;
    }
    // 겹친 선분이 진해지지 않도록 불투명하게 그린 뒤 층 전체에 불투명도 적용
    canvas.saveLayer(layerBounds, _coreLayerPaint);
    _inkBrush.draw(canvas, visiblePath, strokeWidthPixels: inkWidthPixels);
    if (_isChalk) {
      canvas.drawRawPoints(
        PointMode.points,
        _chalkTexture.resolveHoleCoordinates(
          screenSamples: visiblePath.screenSamples,
          strokeWidthPixels: inkWidthPixels,
          startSampleIndex: visiblePath.sampleIndexes.first,
          endSampleIndex: visiblePath.sampleIndexes.last,
        ),
        _chalkHolePaint,
      );
    }
    canvas.restore();
  }

  /// 공 표식: 후광(글로우 있을 때) > 흰 원 > 머리 위치 색 테두리
  void _drawBallMarker(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
  ) {
    final head = visiblePath.head;
    final headColor = _inkBrush.colorAt(
      visiblePath.pathProgressAt(visiblePath.sampleIndexes.last),
    );
    final ballRadiusPixels = _ballRadiusFor(inkWidthPixels);
    if (style.glowLevel != TrajectoryEffectLevel.off) {
      _ballHaloPaint.color = headColor.withValues(alpha: _ballHaloOpacity);
      canvas.drawCircle(
        head,
        ballRadiusPixels * _ballHaloRadiusRatio,
        _ballHaloPaint,
      );
    }
    _ballBorderPaint.color = headColor;
    canvas
      ..drawCircle(head, ballRadiusPixels, _ballFillPaint)
      ..drawCircle(head, ballRadiusPixels, _ballBorderPaint);
  }

  static double _ballRadiusFor(double inkWidthPixels) =>
      math.max(_minimumBallRadiusPixels, inkWidthPixels * _ballRadiusRatio);

  static ImageFilter _blur(double sigmaPixels) =>
      ImageFilter.blur(sigmaX: sigmaPixels, sigmaY: sigmaPixels);
}
