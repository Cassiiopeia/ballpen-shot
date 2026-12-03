import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_brush.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 선 아래 효과 층: 그림자 > 글로우, 층(saveLayer) 단위 블러 1회
class TrajectoryEffectLayers {
  TrajectoryEffectLayers(this.style, this._inkBrush);

  // 글로우 블러 sigma (선 굵기 대비 배율): 좁은 층(soft 공통), 넓은 층(strong 전용)
  static const double _narrowGlowSigmaRatio = 0.8;
  static const double _wideGlowSigmaRatio = 1.8;

  // 글로우 층에 그리는 선 굵기 배율과 층 불투명도
  static const double _narrowGlowWidthFactor = 1.6;
  static const double _wideGlowWidthFactor = 2.6;
  static const double _softGlowOpacity = 0.8;
  static const double _strongNarrowGlowOpacity = 1.0;
  static const double _strongWideGlowOpacity = 0.85;

  // 그림자: 불투명도(soft, strong), 아래 이동 거리와 블러 sigma (선 굵기 대비 배율)
  static const double _softShadowOpacity = 0.35;
  static const double _strongShadowOpacity = 0.6;
  static const double _shadowOffsetRatio = 0.5;
  static const double _shadowSigmaRatio = 0.5;

  // 층 경계 여유 (선 굵기 대비 배율): 그림자, 좁은 글로우, 넓은 글로우 (각각 선 반폭 + 이동 + 블러 3 sigma 이상)
  static const double _shadowBoundsInflationRatio = 3;
  static const double _narrowGlowBoundsInflationRatio = 3.5;
  static const double _wideGlowBoundsInflationRatio = 7;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final TrajectoryStyle style;
  final TrajectoryInkBrush _inkBrush;

  final Paint _shadowLayerPaint = Paint();
  final Paint _narrowGlowLayerPaint = Paint()..blendMode = BlendMode.screen;
  final Paint _wideGlowLayerPaint = Paint()..blendMode = BlendMode.screen;

  /// 굵기에 따라 달라지는 그림자·글로우 필터와 Paint 값 갱신
  void prepare(double inkWidthPixels) {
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
  }

  /// 그림자: 검정 잉크를 아래로 옮겨 블러 층에 그림
  void drawShadow(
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
  void drawGlow(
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

  static ImageFilter _blur(double sigmaPixels) =>
      ImageFilter.blur(sigmaX: sigmaPixels, sigmaY: sigmaPixels);
}
