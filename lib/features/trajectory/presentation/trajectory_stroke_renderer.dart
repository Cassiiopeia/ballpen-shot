import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_accent_layer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ball_marker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_effect_layers.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_head_accent.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_streak_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 선 그리기: 그림자 > 글로우 > 본선(질감) > 밝은 심지 > 속도 잔상 > 공 표식 또는 비행 중 머리 효과(빛·불꽃)
/// 지면 페이드는 층마다 닫기 전에 같은 출발 구간을 지움 (그림자·글로우도 같은 페이드)
/// 효과는 층(saveLayer) 단위 블러 1회, Paint와 필터는 굵기가 바뀔 때만 갱신
class TrajectoryStrokeRenderer {
  TrajectoryStrokeRenderer(TrajectoryStyle style)
    : this._(style, TrajectoryInkBrush(style));

  TrajectoryStrokeRenderer._(this.style, this._inkBrush)
    : _effectLayers = TrajectoryEffectLayers(style, _inkBrush);

  // 형광펜: 굵기 배율, 불투명도
  static const double _highlighterWidthFactor = 1.8;
  static const double _highlighterOpacity = 0.55;

  // 분필 본선 불투명도, 구멍이 지우는 정도
  static const double _chalkOpacity = 0.92;
  static const double _chalkHoleEraseOpacity = 0.55;

  // 밝은 심지 굵기 배율: 글로우 strong, soft
  static const double _strongBrightCoreWidthFactor = 0.45;
  static const double _softBrightCoreWidthFactor = 0.3;

  // 점선 간격 (선 굵기 대비)
  static const double _dotSpacingRatio = 2.1;

  // 전체 층 경계 여유 (선 굵기 대비 배율, 넓은 글로우와 후광이 잘리지 않는 크기)
  static const double _layerBoundsInflationRatio = 8;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final TrajectoryStyle style;
  final TrajectoryInkBrush _inkBrush;
  final TrajectoryEffectLayers _effectLayers;
  final TrajectoryChalkTexture _chalkTexture = TrajectoryChalkTexture();
  final TrajectoryStreakBrush _streakBrush = TrajectoryStreakBrush();
  final TrajectoryBallMarker _ballMarker = TrajectoryBallMarker();
  final TrajectoryHeadAccent _headAccent = TrajectoryHeadAccent();

  final Paint _fadeLayerPaint = Paint();
  final Paint _coreLayerPaint = Paint();
  final Paint _opaqueLayerPaint = Paint();
  final Paint _chalkHolePaint = Paint()
    ..blendMode = BlendMode.dstOut
    ..strokeCap = StrokeCap.round
    ..color = _white.withValues(alpha: _chalkHoleEraseOpacity);

  double _preparedInkWidthPixels = -1;

  bool get _isHighlighter => style.texture == TrajectoryTexture.highlighter;

  bool get _isChalk => style.texture == TrajectoryTexture.chalk;

  /// 경로 진행률(0..1) > 그 위치의 스타일 색 (불투명)
  Color colorAt(double pathProgress) => _inkBrush.colorAt(pathProgress);

  /// 보이는 구간 그리기. strokeWidthPixels는 화면 기준 굵기, opacity는 전체 불투명도
  /// streakLengthPixels는 머리 뒤 속도 잔상 길이 (0이면 잔상 없음), isHeadDrawn이 false면 공 표식 없음 (가상 구간 앞 조각)
  /// flyingHead: 머리가 날아가는 중일 때 곡선과 영상 시각 (null이면 빛·불꽃 머리 없음)
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
    required double opacity,
    double streakLengthPixels = 0,
    bool isHeadDrawn = true,
    ({TrajectoryCurve curve, Duration time})? flyingHead,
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
    _effectLayers.drawShadow(canvas, visiblePath, inkWidthPixels);
    _effectLayers.drawGlow(canvas, visiblePath, inkWidthPixels);
    _drawCore(canvas, visiblePath, inkWidthPixels);
    if (isHeadDrawn) {
      _drawHead(
        canvas,
        visiblePath,
        inkWidthPixels,
        streakLengthPixels,
        flyingHead,
      );
    }
    if (hasFadeLayer) {
      canvas.restore();
    }
  }

  /// 굵기에 따라 달라지는 필터·Paint 값·점선 간격 갱신 (굵기 변경 시에만)
  void _preparePaints(double inkWidthPixels) {
    if (inkWidthPixels == _preparedInkWidthPixels) {
      return;
    }
    _preparedInkWidthPixels = inkWidthPixels;
    _effectLayers.prepare(inkWidthPixels);
    _inkBrush.dotSpacingPixels = inkWidthPixels * _dotSpacingRatio;
    _coreLayerPaint.color = _white.withValues(
      alpha: _isHighlighter ? _highlighterOpacity : _chalkOpacity,
    );
    _chalkHolePaint.strokeWidth = TrajectoryChalkTexture.holeDiameterFor(
      inkWidthPixels,
    );
  }

  /// 본선과 밝은 심지: 반투명 질감, 지면 페이드는 층 안에서 그림
  /// 분필은 층 안에서 구멍을 지움, 글로우가 있으면 밝은 심지를 위에 덮음
  void _drawCore(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
  ) {
    // 색 구간 띠·급커브 메움 원이 겹쳐도 진해지지 않도록 불투명하게 그린 뒤 층 전체에 불투명도 적용
    final isTranslucentTexture = _isHighlighter || _isChalk;
    final hasLayer =
        isTranslucentTexture ||
        _inkBrush.shouldDrawInSeparateLayer(visiblePath);
    if (hasLayer) {
      // 블러가 없는 층은 선이 닿는 범위만 잡아 합성 비용 축소
      canvas.saveLayer(
        visiblePath.bounds.inflate(inkWidthPixels),
        isTranslucentTexture ? _coreLayerPaint : _opaqueLayerPaint,
      );
    }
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
        drawnWidthPixels: inkWidthPixels,
      );
      canvas.restore();
    }
  }

  /// 머리: 속도 잔상 > 공 표식 또는 비행 중 빛·불꽃 (원근에 따라 함께 작아짐)
  void _drawHead(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double inkWidthPixels,
    double streakLengthPixels,
    ({TrajectoryCurve curve, Duration time})? flyingHead,
  ) {
    final hasStreak = streakLengthPixels > 0;
    final hasHeadAccent =
        flyingHead != null &&
        !style.hasBallMarker &&
        style.headEffect != TrajectoryHeadEffect.none;
    if (!hasStreak && !style.hasBallMarker && !hasHeadAccent) {
      return;
    }
    final headProgress = visiblePath.pathProgressAt(
      visiblePath.sampleIndexes.last,
    );
    final headColor = _inkBrush.colorAt(headProgress);
    final headWidthPixels = _inkBrush.depthWidthAt(
      visiblePath,
      visiblePath.sampleIndexes.last,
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
    if (hasHeadAccent) {
      _headAccent.draw(
        canvas,
        visiblePath,
        effect: style.headEffect,
        curve: flyingHead.curve,
        time: flyingHead.time,
        headWidthPixels: math.max(
          headWidthPixels,
          inkWidthPixels * TrajectoryAccentLayer.minimumAccentWidthRatio,
        ),
        headColor: headColor,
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
}
