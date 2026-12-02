import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_launch_fade.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 잉크 색조: base 스타일 색, brightCore 흰색을 섞은 심지, shadow 그림자 검정
enum TrajectoryInkTone { base, brightCore, shadow }

/// 잉크 붓: 보이는 구간을 스타일의 색, 굵기 변화, 원근, 출발 페이드, 선 끝 모양으로 그림
/// 굵기와 색이 일정하면 Path 한 번, 구간별로 다르면 선분을 겹쳐 이음매 제거
class TrajectoryInkBrush {
  TrajectoryInkBrush(this.style)
    : _solidBaseColors = _buildColorSteps(style, hasDepthOpacity: false),
      _baseColors = _buildColorSteps(style),
      _brightCoreColors = _buildColorSteps(
        style,
        whiteMixRatio: style.glowLevel == TrajectoryEffectLevel.strong
            ? _strongBrightCoreWhiteMixRatio
            : _softBrightCoreWhiteMixRatio,
      ),
      _shadowColors = _buildColorSteps(style, isShadow: true);

  // 경로 진행률을 나누는 색 단계 수 (그라데이션, 원근 불투명도)
  static const int _colorStepCount = 64;

  // 밝은 심지에 섞는 흰색 비율: 글로우 strong, soft
  static const double _strongBrightCoreWhiteMixRatio = 0.72;
  static const double _softBrightCoreWhiteMixRatio = 0.32;

  // tapered 꼬리 끝 굵기 배율 (머리 쪽 1배)
  static const double _taperedTailWidthFactor = 0.15;

  // 원근으로 가늘어진 선의 최소 굵기 (논리 픽셀)
  static const double _minimumDepthWidthPixels = 1.2;

  // 그림자의 출발 페이드 반지름 배율 (블러로 번진 그림자가 출발점에 남지 않는 크기)
  static const double _shadowLaunchFadeRadiusFactor = 2;

  // 한 번에 그리는 선분 수 상한 (넘으면 표본을 건너뛰어 이음)
  static const int _maximumSegmentCount = 160;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _black = Color.from(alpha: 1, red: 0, green: 0, blue: 0);

  final TrajectoryStyle style;

  // 진행률별 색 표: 원근 불투명도 없는 스타일 색, 색조별(원근 불투명도 포함)
  final List<Color> _solidBaseColors;
  final List<Color> _baseColors;
  final List<Color> _brightCoreColors;
  final List<Color> _shadowColors;
  final TrajectoryLaunchFade _launchFade = TrajectoryLaunchFade();
  final Paint _inkPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;

  bool get _hasDepth => style.depthLevel != TrajectoryEffectLevel.off;

  // 출발 페이드 대상: 볼펜 질감만 (형광펜, 분필은 펜 자국 그대로 시작)
  bool get _hasLaunchFade => style.texture == TrajectoryTexture.solid;

  // 굵기와 색이 경로 전체에서 일정한지 여부
  bool get isUniform =>
      style.lineEnd == TrajectoryLineEnd.round &&
      style.gradientEndColor == null &&
      style.texture != TrajectoryTexture.chalk &&
      !_hasDepth;

  /// 구간별 불투명도나 출발 페이드 때문에 별도 층에 그려야 하는지 여부
  bool shouldDrawInSeparateLayer(TrajectoryVisiblePath visiblePath) =>
      !isUniform && (_hasDepth || _isLaunchFadeVisible(visiblePath));

  /// 경로 진행률(0..1) > 그 위치의 스타일 색 (불투명)
  Color colorAt(double pathProgress) =>
      _pickColor(_solidBaseColors, pathProgress.clamp(0.0, 1.0));

  /// 원근을 반영한 굵기 (최소 굵기 보장, 원래 굵기보다 굵어지지 않음)
  double depthWidthAt(double pathProgress, double strokeWidthPixels) {
    if (!_hasDepth) {
      return strokeWidthPixels;
    }
    return math.max(
      strokeWidthPixels *
          TrajectoryDepth.widthFactorAt(style.depthLevel, pathProgress),
      math.min(strokeWidthPixels, _minimumDepthWidthPixels),
    );
  }

  /// 보이는 구간 그리기 (opacity는 굵기와 색이 일정한 경우에만 1 미만 허용)
  /// shouldDrawInSeparateLayer가 true면 층 안에서 호출하고 끝에 finishLayer 호출
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
    TrajectoryInkTone tone = TrajectoryInkTone.base,
    double opacity = 1,
  }) {
    final colors = switch (tone) {
      TrajectoryInkTone.base => _baseColors,
      TrajectoryInkTone.brightCore => _brightCoreColors,
      TrajectoryInkTone.shadow => _shadowColors,
    };
    _inkPaint.strokeCap = style.texture == TrajectoryTexture.highlighter
        ? StrokeCap.square
        : StrokeCap.round;

    if (isUniform) {
      final color = colors.first;
      final launchFadeRadiusFactor = _launchFadeRadiusFactorOf(tone);
      _inkPaint
        ..blendMode = BlendMode.srcOver
        ..shader =
            _isLaunchFadeVisible(
              visiblePath,
              radiusFactor: launchFadeRadiusFactor,
            )
            ? _launchFade.inkShaderFor(
                visiblePath,
                color,
                radiusFactor: launchFadeRadiusFactor,
              )
            : null
        ..color = opacity < 1
            ? color.withValues(alpha: color.a * opacity)
            : color
        ..strokeWidth = strokeWidthPixels;
      canvas.drawPath(visiblePath.path, _inkPaint);
      return;
    }
    _drawVaryingSegments(canvas, visiblePath, strokeWidthPixels, colors);
  }

  /// 층 마무리: 구간별로 그린 선의 출발점 둘레를 지움 (층을 닫기 직전에 호출)
  void finishLayer(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    TrajectoryInkTone tone = TrajectoryInkTone.base,
  }) {
    final radiusFactor = _launchFadeRadiusFactorOf(tone);
    if (!isUniform &&
        _isLaunchFadeVisible(visiblePath, radiusFactor: radiusFactor)) {
      _launchFade.erase(canvas, visiblePath, radiusFactor: radiusFactor);
    }
  }

  bool _isLaunchFadeVisible(
    TrajectoryVisiblePath visiblePath, {
    double radiusFactor = 1,
  }) =>
      _hasLaunchFade &&
      visiblePath.isLaunchZoneVisible(radiusFactor: radiusFactor);

  static double _launchFadeRadiusFactorOf(TrajectoryInkTone tone) =>
      tone == TrajectoryInkTone.shadow ? _shadowLaunchFadeRadiusFactor : 1;

  /// 선분마다 굵기와 색을 정해 그림 (끝 모양이 겹쳐 이음매가 보이지 않음)
  /// 원근은 뒤 선분이 앞 선분의 겹친 부분을 덮어써 불투명도가 쌓이지 않음
  void _drawVaryingSegments(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    List<Color> colors,
  ) {
    final points = visiblePath.points;
    final sampleIndexes = visiblePath.sampleIndexes;
    final tailSampleIndex = sampleIndexes.first;
    final visibleSampleRange = sampleIndexes.last - tailSampleIndex;
    final isTapered = style.lineEnd == TrajectoryLineEnd.tapered;
    final isChalk = style.texture == TrajectoryTexture.chalk;
    final lastPointIndex = points.length - 1;
    final pointStride = math.max(
      1,
      (lastPointIndex / _maximumSegmentCount).ceil(),
    );
    _inkPaint
      ..shader = null
      ..blendMode = _hasDepth ? BlendMode.src : BlendMode.srcOver;

    for (
      var pointIndex = 0;
      pointIndex < lastPointIndex;
      pointIndex += pointStride
    ) {
      final segmentEndPointIndex = math.min(
        pointIndex + pointStride,
        lastPointIndex,
      );
      final segmentStartSampleIndex = sampleIndexes[pointIndex];
      final segmentEndSampleIndex = sampleIndexes[segmentEndPointIndex];
      final segmentMiddleProgress = visiblePath.pathProgressAt(
        (segmentStartSampleIndex + segmentEndSampleIndex) / 2,
      );
      var widthPixels = depthWidthAt(segmentMiddleProgress, strokeWidthPixels);
      if (isTapered && visibleSampleRange > 0) {
        final headwardFraction =
            (segmentEndSampleIndex - tailSampleIndex) / visibleSampleRange;
        widthPixels *=
            _taperedTailWidthFactor +
            (1 - _taperedTailWidthFactor) * headwardFraction;
      }
      if (isChalk) {
        widthPixels *= TrajectoryChalkTexture.widthFactorAt(
          segmentStartSampleIndex.floor(),
        );
      }
      _inkPaint
        ..color = _pickColor(colors, segmentMiddleProgress)
        ..strokeWidth = widthPixels;
      canvas.drawLine(
        points[pointIndex],
        points[segmentEndPointIndex],
        _inkPaint,
      );
    }
  }

  static Color _pickColor(List<Color> colors, double pathProgress) =>
      colors[(pathProgress * (colors.length - 1)).round()];

  /// 진행률별 색 표: 스타일 색(단색, 그라데이션)에 흰색 섞기, 원근 불투명도 반영
  /// 색과 불투명도가 일정하면 1단계
  static List<Color> _buildColorSteps(
    TrajectoryStyle style, {
    double whiteMixRatio = 0,
    bool isShadow = false,
    bool hasDepthOpacity = true,
  }) {
    final gradientEndColor = isShadow ? null : style.gradientEndColor;
    final isDepthApplied =
        hasDepthOpacity && style.depthLevel != TrajectoryEffectLevel.off;
    final stepCount = gradientEndColor == null && !isDepthApplied
        ? 1
        : _colorStepCount;
    return List<Color>.generate(stepCount, (stepIndex) {
      final pathProgress = stepCount == 1 ? 0.0 : stepIndex / (stepCount - 1);
      final stepColor = isShadow
          ? _black
          : Color.lerp(
              gradientEndColor == null
                  ? style.color
                  : Color.lerp(style.color, gradientEndColor, pathProgress),
              _white,
              whiteMixRatio,
            )!;
      return isDepthApplied
          ? stepColor.withValues(
              alpha:
                  stepColor.a *
                  TrajectoryDepth.opacityAt(style.depthLevel, pathProgress),
            )
          : stepColor;
    }, growable: false);
  }
}
