import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_dot_stroke.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ground_fade_mask.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_colors.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ribbon_path.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 잉크 색조: base 스타일 색, brightCore 흰색을 섞은 심지, shadow 그림자 검정
enum TrajectoryInkTone { base, brightCore, shadow }

/// 잉크 붓: 보이는 구간을 스타일의 색, 원근(상시), 꼬리 굵기, 선 끝 모양, 선 모양(실선·점선)으로 그림
/// 굵기가 변하는 선을 외곽선 하나(가변 폭 띠)로 채움 > 조각 이음매·계단·끝 떨림 없음, 색이 변하면 색 구간별 띠
/// 항상 불투명 색으로 그림 (반투명 질감은 호출부 층 불투명도로), 지면 페이드는 층을 닫기 전 finishLayer에서 적용
class TrajectoryInkBrush {
  TrajectoryInkBrush(this.style)
    : _baseColors = TrajectoryInkColors.buildSteps(style),
      _brightCoreColors = TrajectoryInkColors.buildSteps(
        style,
        whiteMixRatio: style.glowLevel == TrajectoryEffectLevel.strong
            ? _strongBrightCoreWhiteMixRatio
            : _softBrightCoreWhiteMixRatio,
      ),
      _shadowColors = TrajectoryInkColors.buildSteps(style, isShadow: true);

  // 밝은 심지에 섞는 흰색 비율: 글로우 strong, soft
  static const double _strongBrightCoreWhiteMixRatio = 0.72;
  static const double _softBrightCoreWhiteMixRatio = 0.32;

  // tapered 꼬리 끝 굵기 배율 (머리 쪽 1배)
  static const double _taperedTailWidthFactor = 0.15;

  // 원근으로 가늘어진 선의 최소 굵기 (논리 픽셀)
  static const double _minimumDepthWidthPixels = 1.2;

  final TrajectoryStyle style;

  // 진행률별 색 표: 색조별 (단색이면 1단계)
  final List<Color> _baseColors;
  final List<Color> _brightCoreColors;
  final List<Color> _shadowColors;
  final TrajectoryGroundFadeMask _groundFadeMask = TrajectoryGroundFadeMask();
  final TrajectoryRibbonPath _ribbonPath = TrajectoryRibbonPath();
  final Paint _inkPaint = Paint()..style = PaintingStyle.fill;
  final TrajectoryDotStroke _dotStroke = TrajectoryDotStroke();

  // 점선 간격 (논리 픽셀): 기준 선 굵기로 정함 > 글로우·그림자 층의 굵은 선도 같은 자리에 점
  double dotSpacingPixels = 0;

  // 띠 입력 버퍼: 중심점, 표본 인덱스, 굵기 (같은 순서)
  final List<Offset> _ribbonCenters = <Offset>[];
  final List<double> _ribbonSampleIndexes = <double>[];
  final List<double> _ribbonWidths = <double>[];

  // 지면 페이드 대상: 볼펜, 형광펜 (분필은 펜 자국 그대로 시작)
  bool get _hasGroundFade =>
      style.isGroundFadeEnabled && style.texture != TrajectoryTexture.chalk;

  /// 지면 페이드(출발 구간 지우기) 때문에 별도 층이 필요한지 여부
  bool shouldDrawInSeparateLayer(TrajectoryVisiblePath visiblePath) =>
      _isGroundFadeVisible(visiblePath);

  /// 경로 진행률(0..1) > 그 위치의 스타일 색 (불투명)
  Color colorAt(double pathProgress) =>
      TrajectoryInkColors.pick(_baseColors, pathProgress.clamp(0.0, 1.0));

  /// 원근을 반영한 굵기 (최소 굵기 보장, 원래 굵기보다 굵어지지 않음, 배율은 TrajectoryDepth)
  double depthWidthAt(
    TrajectoryVisiblePath visiblePath,
    double sampleIndex,
    double strokeWidthPixels,
  ) => math.max(
    strokeWidthPixels * visiblePath.depthWidthFactorAt(sampleIndex),
    math.min(strokeWidthPixels, _minimumDepthWidthPixels),
  );

  /// 보이는 구간 그리기: 가변 폭 띠(원근·꼬리·분필 굵기)를 색 구간별 외곽선으로 채움, 점선은 같은 굵기의 점
  /// shouldDrawInSeparateLayer가 true면 층 안에서 호출하고 끝에 finishLayer 호출
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
    TrajectoryInkTone tone = TrajectoryInkTone.base,
  }) {
    final colors = switch (tone) {
      TrajectoryInkTone.base => _baseColors,
      TrajectoryInkTone.brightCore => _brightCoreColors,
      TrajectoryInkTone.shadow => _shadowColors,
    };
    final peakColor = style.peakColor;
    final isPeakColorSplit =
        peakColor != null && tone == TrajectoryInkTone.base;
    if (style.linePattern == TrajectoryLinePattern.dotted) {
      _dotStroke.draw(
        canvas,
        visiblePath,
        spacingPixels: dotSpacingPixels,
        widthAt: (sampleIndex) =>
            _widthAt(visiblePath, strokeWidthPixels, sampleIndex),
        colorAt: (sampleIndex) => isPeakColorSplit
            ? (sampleIndex < visiblePath.peakColorSplitSampleIndex
                  ? style.color
                  : peakColor)
            : TrajectoryInkColors.pick(
                colors,
                visiblePath.pathProgressAt(sampleIndex).clamp(0.0, 1.0),
              ),
      );
      return;
    }
    _collectRibbonPoints(
      visiblePath,
      strokeWidthPixels,
      splitSampleIndex: isPeakColorSplit
          ? visiblePath.peakColorSplitSampleIndex
          : null,
    );
    _inkPaint.blendMode = BlendMode.srcOver;
    if (isPeakColorSplit) {
      // 높이 기준 2색: 전환 지점 앞 color, 뒤 peakColor
      final splitSampleIndex = visiblePath.peakColorSplitSampleIndex;
      _drawColorBands(canvas, <Color>[
        style.color,
        peakColor,
      ], (sampleIndex) => sampleIndex < splitSampleIndex ? 0 : 1);
      return;
    }
    if (colors.length == 1) {
      _fillBand(canvas, 0, _ribbonCenters.length - 1, colors.first);
      return;
    }
    _drawColorBands(
      canvas,
      colors,
      (sampleIndex) =>
          (visiblePath.pathProgressAt(sampleIndex).clamp(0.0, 1.0) *
                  (colors.length - 1))
              .round(),
    );
  }

  /// 띠 입력: 보이는 점·표본 인덱스·굵기 (2색 전환 지점이 구간 안이면 그 점을 끼워 넣음)
  void _collectRibbonPoints(
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels, {
    double? splitSampleIndex,
  }) {
    _ribbonCenters.clear();
    _ribbonSampleIndexes.clear();
    _ribbonWidths.clear();
    final sampleIndexes = visiblePath.sampleIndexes;
    for (var index = 0; index < visiblePath.points.length; index++) {
      final sampleIndex = sampleIndexes[index];
      if (splitSampleIndex != null &&
          index > 0 &&
          sampleIndexes[index - 1] < splitSampleIndex &&
          splitSampleIndex < sampleIndex) {
        _addRibbonPoint(
          visiblePath,
          strokeWidthPixels,
          visiblePath.pointAtSampleIndex(splitSampleIndex),
          splitSampleIndex,
        );
      }
      _addRibbonPoint(
        visiblePath,
        strokeWidthPixels,
        visiblePath.points[index],
        sampleIndex,
      );
    }
  }

  void _addRibbonPoint(
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    Offset center,
    double sampleIndex,
  ) {
    _ribbonCenters.add(center);
    _ribbonSampleIndexes.add(sampleIndex);
    _ribbonWidths.add(_widthAt(visiblePath, strokeWidthPixels, sampleIndex));
  }

  /// 같은 색 선분끼리 묶어 띠 하나씩 채움 (앞 구간은 다음 점까지 늘려 뒤 구간 아래에 깔음 > 경계 틈 없음)
  void _drawColorBands(
    Canvas canvas,
    List<Color> colors,
    int Function(double sampleIndex) colorIndexOf,
  ) {
    final lastPointIndex = _ribbonCenters.length - 1;
    if (lastPointIndex == 0) {
      _fillBand(canvas, 0, 0, colors[colorIndexOf(_ribbonSampleIndexes[0])]);
      return;
    }
    var bandStartIndex = 0;
    var bandColorIndex = colorIndexOf(_segmentMiddleSampleIndex(0));
    for (var segmentIndex = 1; segmentIndex < lastPointIndex; segmentIndex++) {
      final colorIndex = colorIndexOf(_segmentMiddleSampleIndex(segmentIndex));
      if (colorIndex == bandColorIndex) continue;
      _fillBand(
        canvas,
        bandStartIndex,
        segmentIndex + 1,
        colors[bandColorIndex],
        isEndCapped: false,
      );
      bandStartIndex = segmentIndex;
      bandColorIndex = colorIndex;
    }
    _fillBand(canvas, bandStartIndex, lastPointIndex, colors[bandColorIndex]);
  }

  double _segmentMiddleSampleIndex(int segmentIndex) =>
      (_ribbonSampleIndexes[segmentIndex] +
          _ribbonSampleIndexes[segmentIndex + 1]) /
      2;

  /// 띠 점 구간 [startIndex, endIndex]를 한 색 외곽선으로 채움, 안쪽이 접힌 급커브 점은 원으로 메움
  /// 끝 모양: 보이는 구간 양 끝만 선 끝(형광펜 평평, 그 외 둥글게), 색 구간 경계는 잘린 끝
  void _fillBand(
    Canvas canvas,
    int startIndex,
    int endIndex,
    Color color, {
    bool isEndCapped = true,
  }) {
    final lineCap = style.texture == TrajectoryTexture.highlighter
        ? TrajectoryRibbonCap.square
        : TrajectoryRibbonCap.round;
    final path = _ribbonPath.build(
      centers: _ribbonCenters.sublist(startIndex, endIndex + 1),
      widths: _ribbonWidths.sublist(startIndex, endIndex + 1),
      startCap: startIndex == 0 ? lineCap : TrajectoryRibbonCap.butt,
      endCap: isEndCapped && endIndex == _ribbonCenters.length - 1
          ? lineCap
          : TrajectoryRibbonCap.butt,
    );
    _inkPaint.color = color;
    canvas.drawPath(path, _inkPaint);
    for (final (center, width) in _ribbonPath.foldPoints) {
      canvas.drawCircle(center, width / 2, _inkPaint);
    }
  }

  /// 층 마무리: 지면 페이드 구간을 경로를 따라 지움 (층을 닫기 직전에 호출)
  /// drawnWidthPixels는 이 층에 그린 가장 굵은 선
  void finishLayer(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double drawnWidthPixels,
  }) {
    if (_isGroundFadeVisible(visiblePath)) {
      _groundFadeMask.erase(
        canvas,
        visiblePath,
        drawnWidthPixels: drawnWidthPixels,
      );
    }
  }

  bool _isGroundFadeVisible(TrajectoryVisiblePath visiblePath) =>
      _hasGroundFade && visiblePath.isGroundFadeZoneVisible;

  /// 점 굵기: 원근 > tapered 꼬리 > 분필 굵기 흔들림 순서로 적용
  double _widthAt(
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    double sampleIndex,
  ) {
    var widthPixels = depthWidthAt(visiblePath, sampleIndex, strokeWidthPixels);
    final tailSampleIndex = visiblePath.sampleIndexes.first;
    final visibleSampleRange = visiblePath.sampleIndexes.last - tailSampleIndex;
    if (style.lineEnd == TrajectoryLineEnd.tapered && visibleSampleRange > 0) {
      final headwardFraction =
          (sampleIndex - tailSampleIndex) / visibleSampleRange;
      widthPixels *=
          _taperedTailWidthFactor +
          (1 - _taperedTailWidthFactor) * headwardFraction;
    }
    if (style.texture == TrajectoryTexture.chalk) {
      // 표본 사이 보간: 머리가 표본을 지날 때 굵기가 튀지 않음
      final lowerSampleIndex = sampleIndex.floor();
      widthPixels *= lerpDouble(
        TrajectoryChalkTexture.widthFactorAt(lowerSampleIndex),
        TrajectoryChalkTexture.widthFactorAt(lowerSampleIndex + 1),
        sampleIndex - lowerSampleIndex,
      )!;
    }
    return widthPixels;
  }
}
