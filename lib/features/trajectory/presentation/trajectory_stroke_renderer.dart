import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ball_marker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_streak_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 선 그리기: 그림자 > 글로우 > 가장자리 > 본선(질감) > 밝은 심지 > 속도 잔상 > 공 표식
/// 지면 페이드는 층마다 닫기 전에 같은 출발 구간을 지움 (그림자·글로우도 같은 페이드)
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

  // 밝은 심지 굵기 배율: 글로우 strong, soft
  static const double _strongBrightCoreWidthFactor = 0.45;
  static const double _softBrightCoreWidthFactor = 0.3;

  // 그림자: 불투명도(soft, strong), 아래 이동 거리와 블러 sigma (선 굵기 대비 배율)
  static const double _softShadowOpacity = 0.35;
  static const double _strongShadowOpacity = 0.6;
  static const double _shadowOffsetRatio = 0.5;
  static const double _shadowSigmaRatio = 0.5;

  // 층 경계 여유 (선 굵기 대비 배율): 전체(넓은 글로우와 후광이 잘리지 않는 크기),
  // 그림자, 좁은 글로우, 넓은 글로우 (각각 선 반폭 + 이동 + 블러 3 sigma 이상)
  static const double _layerBoundsInflationRatio = 8;
  static const double _shadowBoundsInflationRatio = 3;
  static const double _narrowGlowBoundsInflationRatio = 3.5;
  static const double _wideGlowBoundsInflationRatio = 7;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final TrajectoryStyle style;
  final TrajectoryInkBrush _inkBrush;
  final TrajectoryChalkTexture _chalkTexture = TrajectoryChalkTexture();
  final TrajectoryStreakBrush _streakBrush = TrajectoryStreakBrush();
  final TrajectoryBallMarker _ballMarker = TrajectoryBallMarker();

  final Paint _fadeLayerPaint = Paint();
  final Paint _shadowLayerPaint = Paint();
  final Paint _narrowGlowLayerPaint = Paint()..blendMode = BlendMode.screen;
  final Paint _wideGlowLayerPaint = Paint()..blendMode = BlendMode.screen;
  final Paint _coreLayerPaint = Paint();
  final Paint _opaqueLayerPaint = Paint();
  final Paint _chalkHolePaint = Paint()
    ..blendMode = BlendMode.dstOut
    ..strokeCap = StrokeCap.round
    ..color = _white.withValues(alpha: _chalkHoleEraseOpacity);

  double _preparedInkWidthPixels = -1;

  bool get _isHighlighter => style.texture == TrajectoryTexture.highlighter;

  bool get _isChalk => style.texture == TrajectoryTexture.chalk;

  /// 보이는 구간 그리기. strokeWidthPixels는 화면 기준 굵기, opacity는 전체 불투명도
  /// streakLengthPixels는 머리 뒤 속도 잔상 길이 (0이면 잔상 없음)
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
    required double opacity,
    double streakLengthPixels = 0,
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
    _drawShadow(canvas, visiblePath, inkWidthPixels);
    _drawGlow(canvas, visiblePath, inkWidthPixels);
    _drawCore(canvas, visiblePath, inkWidthPixels);
    _drawHead(canvas, visiblePath, inkWidthPixels, streakLengthPixels);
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
  }

  /// 그림자: 검정 잉크를 아래로 옮겨 블러 층에 그림
  void _drawShadow(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
  ) {
    if (style.shadowLevel == TrajectoryEffectLevel.off) {
      return;
    }
    canvas
      ..saveLayer(
        visiblePath.bounds.inflate(
          inkWidthPixels * _shadowBoundsInflationRatio,
        ),
        _shadowLayerPaint,
      )
      ..translate(0, inkWidthPixels * _shadowOffsetRatio);
    _inkBrush.draw(
      canvas,
      visiblePath,
      strokeWidthPixels: inkWidthPixels,
      tone: TrajectoryInkTone.shadow,
    );
    _inkBrush.finishLayer(
      canvas,
      visiblePath,
      drawnWidthPixels: inkWidthPixels,
    );
    canvas.restore();
  }

  /// 글로우: soft 좁은 블러 1층, strong 넓은 블러 > 좁은 블러 2층
  void _drawGlow(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
  ) {
    if (style.glowLevel == TrajectoryEffectLevel.off) {
      return;
    }
    if (style.glowLevel == TrajectoryEffectLevel.strong) {
      canvas.saveLayer(
        visiblePath.bounds.inflate(
          inkWidthPixels * _wideGlowBoundsInflationRatio,
        ),
        _wideGlowLayerPaint,
      );
      _inkBrush.draw(
        canvas,
        visiblePath,
        strokeWidthPixels: inkWidthPixels * _wideGlowWidthFactor,
      );
      _inkBrush.finishLayer(
        canvas,
        visiblePath,
        drawnWidthPixels: inkWidthPixels * _wideGlowWidthFactor,
      );
      canvas.restore();
    }
    canvas.saveLayer(
      visiblePath.bounds.inflate(
        inkWidthPixels * _narrowGlowBoundsInflationRatio,
      ),
      _narrowGlowLayerPaint,
    );
    _inkBrush.draw(
      canvas,
      visiblePath,
      strokeWidthPixels: inkWidthPixels * _narrowGlowWidthFactor,
    );
    _inkBrush.finishLayer(
      canvas,
      visiblePath,
      drawnWidthPixels: inkWidthPixels * _narrowGlowWidthFactor,
    );
    canvas.restore();
  }

  /// 가장자리, 본선과 밝은 심지: 반투명 질감, 반투명 가장자리, 지면 페이드는 층 안에서 그림
  /// 분필은 층 안에서 구멍을 지움, 글로우가 있으면 밝은 심지를 위에 덮음
  void _drawCore(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
  ) {
    // 겹친 선분이 진해지지 않도록 불투명하게 그린 뒤 층 전체에 불투명도 적용
    final isTranslucentTexture = _isHighlighter || _isChalk;
    final hasLayer =
        (isTranslucentTexture && !_inkBrush.isUniform) ||
        _inkBrush.shouldDrawInSeparateLayer(visiblePath);
    if (hasLayer) {
      // 블러가 없는 층은 선이 닿는 범위만 잡아 합성 비용 축소
      canvas.saveLayer(
        visiblePath.bounds.inflate(inkWidthPixels),
        isTranslucentTexture ? _coreLayerPaint : _opaqueLayerPaint,
      );
    }
    _inkBrush.drawEdge(canvas, visiblePath, strokeWidthPixels: inkWidthPixels);
    _inkBrush.draw(
      canvas,
      visiblePath,
      strokeWidthPixels: inkWidthPixels,
      opacity: _isHighlighter && !hasLayer ? _highlighterOpacity : 1,
    );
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
    if (style.glowLevel != TrajectoryEffectLevel.off) {
      final isStrongGlow = style.glowLevel == TrajectoryEffectLevel.strong;
      _inkBrush.draw(
        canvas,
        visiblePath,
        strokeWidthPixels:
            inkWidthPixels *
            (isStrongGlow
                ? _strongBrightCoreWidthFactor
                : _softBrightCoreWidthFactor),
        tone: TrajectoryInkTone.brightCore,
      );
    }
    if (hasLayer) {
      _inkBrush.finishLayer(
        canvas,
        visiblePath,
        drawnWidthPixels: _inkBrush.hasEdge
            ? TrajectoryInkBrush.edgeOuterWidthOf(inkWidthPixels)
            : inkWidthPixels,
      );
      canvas.restore();
    }
  }

  /// 머리: 속도 잔상 > 공 표식 (원근에 따라 함께 작아짐)
  void _drawHead(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
    double streakLengthPixels,
  ) {
    final hasStreak = streakLengthPixels > 0;
    if (!hasStreak && !style.hasBallMarker) {
      return;
    }
    final headProgress = visiblePath.pathProgressAt(
      visiblePath.sampleIndexes.last,
    );
    final headColor = _inkBrush.colorAt(headProgress);
    final headWidthPixels = _inkBrush.depthWidthAt(
      visiblePath,
      headProgress,
      inkWidthPixels,
    );
    if (hasStreak) {
      _streakBrush.draw(
        canvas,
        visiblePath,
        lengthPixels: streakLengthPixels,
        headWidthPixels: headWidthPixels,
        color: headColor,
      );
    }
    if (style.hasBallMarker) {
      _ballMarker.draw(
        canvas,
        center: visiblePath.head,
        inkWidthPixels: inkWidthPixels,
        depthFactor: headWidthPixels / inkWidthPixels,
        color: headColor,
      );
    }
  }

  static ImageFilter _blur(double sigmaPixels) =>
      ImageFilter.blur(sigmaX: sigmaPixels, sigmaY: sigmaPixels);
}
