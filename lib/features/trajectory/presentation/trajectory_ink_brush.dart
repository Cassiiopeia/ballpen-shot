import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ground_fade_mask.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_peak_color_paths.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 잉크 색조: base 스타일 색, brightCore 흰색을 섞은 심지, shadow 그림자 검정
enum TrajectoryInkTone { base, brightCore, shadow }

/// 잉크 붓: 보이는 구간을 스타일의 색, 굵기 변화, 원근, 가장자리, 선 끝 모양으로 그림
/// 굵기와 색이 일정하면 Path 한 번, 구간별로 다르면 선분을 겹쳐 이음매 제거
/// 지면 페이드는 층을 닫기 전 finishLayer에서 출발 구간을 지워 적용
class TrajectoryInkBrush {
  TrajectoryInkBrush(this.style)
    : _baseColors = _buildColorSteps(style),
      _brightCoreColors = _buildColorSteps(
        style,
        whiteMixRatio: style.glowLevel == TrajectoryEffectLevel.strong
            ? _strongBrightCoreWhiteMixRatio
            : _softBrightCoreWhiteMixRatio,
      ),
      _shadowColors = _buildColorSteps(style, isShadow: true);

  // 경로 진행률을 나누는 색 단계 수 (그라데이션)
  static const int _colorStepCount = 64;

  // 밝은 심지에 섞는 흰색 비율: 글로우 strong, soft
  static const double _strongBrightCoreWhiteMixRatio = 0.72;
  static const double _softBrightCoreWhiteMixRatio = 0.32;

  // tapered 꼬리 끝 굵기 배율 (머리 쪽 1배)
  static const double _taperedTailWidthFactor = 0.15;

  // 원근으로 가늘어진 선의 최소 굵기 (논리 픽셀)
  static const double _minimumDepthWidthPixels = 1.2;

  // 가장자리 한쪽 폭: 본선 굵기 대비 배율, 최소 (논리 픽셀), 검정 불투명도
  static const double _edgeWidthRatio = 0.07;
  static const double _minimumEdgeWidthPixels = 0.75;
  static const double _edgeOpacity = 0.22;

  // 한 번에 그리는 선분 수 상한 (넘으면 표본을 건너뛰어 이음)
  static const int _maximumSegmentCount = 160;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _black = Color.from(alpha: 1, red: 0, green: 0, blue: 0);
  static final List<Color> _edgeColors = <Color>[
    _black.withValues(alpha: _edgeOpacity),
  ];

  final TrajectoryStyle style;

  // 진행률별 색 표: 색조별 (단색이면 1단계)
  final List<Color> _baseColors;
  final List<Color> _brightCoreColors;
  final List<Color> _shadowColors;
  final TrajectoryGroundFadeMask _groundFadeMask = TrajectoryGroundFadeMask();
  // 높이 기준 2색 머리 끝 원
  final Paint _headDotPaint = Paint();
  final Paint _inkPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;

  bool get _hasDepth => style.depthLevel != TrajectoryEffectLevel.off;

  // 지면 페이드 대상: 볼펜, 형광펜 (분필은 펜 자국 그대로 시작)
  bool get _hasGroundFade =>
      style.isGroundFadeEnabled && style.texture != TrajectoryTexture.chalk;

  // 가장자리 대상: 볼펜 질감만
  bool get hasEdge => style.hasEdge && style.texture == TrajectoryTexture.solid;

  // 굵기와 색이 경로 전체에서 일정한지 여부
  bool get isUniform =>
      style.lineEnd == TrajectoryLineEnd.round &&
      style.gradientEndColor == null &&
      style.texture != TrajectoryTexture.chalk &&
      !_hasDepth;

  /// 지면 페이드(출발 구간 지우기)나 반투명 가장자리 선분 때문에 별도 층이 필요한지 여부
  bool shouldDrawInSeparateLayer(TrajectoryVisiblePath visiblePath) =>
      _isGroundFadeVisible(visiblePath) || (hasEdge && !isUniform);

  /// 경로 진행률(0..1) > 그 위치의 스타일 색 (불투명)
  Color colorAt(double pathProgress) =>
      _pickColor(_baseColors, pathProgress.clamp(0.0, 1.0));

  /// 본선 굵기 > 가장자리를 더한 바깥 굵기 (양쪽 테두리 포함)
  static double edgeOuterWidthOf(double inkWidthPixels) =>
      inkWidthPixels +
      2 * math.max(_minimumEdgeWidthPixels, inkWidthPixels * _edgeWidthRatio);

  /// 원근을 반영한 굵기 (최소 굵기 보장, 원래 굵기보다 굵어지지 않음)
  /// 지면 페이드가 있으면 선이 불투명해지는 지점부터 가늘어짐 (페이드 구간은 출발 굵기)
  double depthWidthAt(
    TrajectoryVisiblePath visiblePath,
    double pathProgress,
    double strokeWidthPixels,
  ) {
    if (!_hasDepth) {
      return strokeWidthPixels;
    }
    return math.max(
      strokeWidthPixels *
          TrajectoryDepth.widthFactorAt(
            style.depthLevel,
            _depthProgressOf(visiblePath, pathProgress),
          ),
      math.min(strokeWidthPixels, _minimumDepthWidthPixels),
    );
  }

  /// 경로 진행률 > 원근 진행률 (지면 페이드 불투명 도달 지점 0 > 경로 끝 1)
  double _depthProgressOf(
    TrajectoryVisiblePath visiblePath,
    double pathProgress,
  ) {
    final depthStartProgress = _hasGroundFade
        ? visiblePath.groundFadeEndProgress
        : 0.0;
    if (depthStartProgress >= 1) {
      return 0;
    }
    return ((pathProgress - depthStartProgress) / (1 - depthStartProgress))
        .clamp(0.0, 1.0);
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
    final peakColor = style.peakColor;
    if (peakColor != null && tone == TrajectoryInkTone.base) {
      _drawPeakColorPaths(canvas, visiblePath, strokeWidthPixels, peakColor);
      return;
    }
    if (isUniform) {
      final color = colors.first;
      _drawUniformPath(
        canvas,
        visiblePath,
        strokeWidthPixels,
        opacity < 1 ? color.withValues(alpha: color.a * opacity) : color,
      );
      return;
    }
    _drawVaryingSegments(canvas, visiblePath, strokeWidthPixels, colors);
  }

  /// 높이 기준 2색: 전환 지점 앞은 color, 뒤는 peakColor를 Path 하나씩 그림
  /// 뒤 구간은 시작을 평평하게 잘라 전환 지점에서 칼같이 바뀜, 머리 끝만 원으로 둥글게
  /// 뒤 구간을 나중에 그려 앞 구간의 둥근 끝을 덮음 (반투명 겹침 자국 없음)
  void _drawPeakColorPaths(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    Color peakColor,
  ) {
    final splitPaths = TrajectoryPeakColorPaths.split(visiblePath);
    _inkPaint
      ..blendMode = BlendMode.srcOver
      ..strokeWidth = strokeWidthPixels;
    if (splitPaths.beforePath != null) {
      _inkPaint.color = style.color;
      canvas.drawPath(splitPaths.beforePath!, _inkPaint);
    }
    if (splitPaths.afterPath != null) {
      _inkPaint
        ..color = peakColor
        ..strokeCap = StrokeCap.butt;
      canvas.drawPath(splitPaths.afterPath!, _inkPaint);
      canvas.drawCircle(
        visiblePath.head,
        strokeWidthPixels / 2,
        _headDotPaint..color = peakColor,
      );
    }
  }

  /// 가장자리: 본선 아래 같은 경로를 조금 더 굵게 반투명 검정으로 (본선보다 먼저 호출)
  /// 선분은 src 합성이라 겹친 부분이 진해지지 않음 (구슬 이음매 없음, 층 안에서만)
  void drawEdge(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double strokeWidthPixels,
  }) {
    if (!hasEdge) {
      return;
    }
    _inkPaint.strokeCap = StrokeCap.round;
    if (isUniform) {
      _drawUniformPath(
        canvas,
        visiblePath,
        edgeOuterWidthOf(strokeWidthPixels),
        _edgeColors.first,
      );
      return;
    }
    _drawVaryingSegments(
      canvas,
      visiblePath,
      strokeWidthPixels,
      _edgeColors,
      isEdge: true,
    );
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

  void _drawUniformPath(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    Color color,
  ) {
    _inkPaint
      ..blendMode = BlendMode.srcOver
      ..color = color
      ..strokeWidth = strokeWidthPixels;
    canvas.drawPath(visiblePath.path, _inkPaint);
  }

  /// 선분마다 굵기와 색을 정해 그림 (끝 모양이 겹쳐 이음매가 보이지 않음)
  /// isEdge: 굵기에 가장자리를 더하고 src 합성 (반투명 겹침이 쌓이지 않음)
  void _drawVaryingSegments(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    List<Color> colors, {
    bool isEdge = false,
  }) {
    final points = visiblePath.points;
    final sampleIndexes = visiblePath.sampleIndexes;
    final lastPointIndex = points.length - 1;
    final pointStride = math.max(
      1,
      (lastPointIndex / _maximumSegmentCount).ceil(),
    );
    _inkPaint.blendMode = isEdge ? BlendMode.src : BlendMode.srcOver;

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
      final widthPixels = _segmentWidthAt(
        visiblePath,
        strokeWidthPixels,
        segmentMiddleProgress,
        segmentStartSampleIndex,
        segmentEndSampleIndex,
      );
      _inkPaint
        ..color = _pickColor(colors, segmentMiddleProgress)
        ..strokeWidth = isEdge ? edgeOuterWidthOf(widthPixels) : widthPixels;
      canvas.drawLine(
        points[pointIndex],
        points[segmentEndPointIndex],
        _inkPaint,
      );
    }
  }

  /// 선분 굵기: 원근 > tapered 꼬리 > 분필 굵기 흔들림 순서로 적용
  double _segmentWidthAt(
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    double segmentMiddleProgress,
    double segmentStartSampleIndex,
    double segmentEndSampleIndex,
  ) {
    var widthPixels = depthWidthAt(
      visiblePath,
      segmentMiddleProgress,
      strokeWidthPixels,
    );
    final tailSampleIndex = visiblePath.sampleIndexes.first;
    final visibleSampleRange = visiblePath.sampleIndexes.last - tailSampleIndex;
    if (style.lineEnd == TrajectoryLineEnd.tapered && visibleSampleRange > 0) {
      final headwardFraction =
          (segmentEndSampleIndex - tailSampleIndex) / visibleSampleRange;
      widthPixels *=
          _taperedTailWidthFactor +
          (1 - _taperedTailWidthFactor) * headwardFraction;
    }
    if (style.texture == TrajectoryTexture.chalk) {
      widthPixels *= TrajectoryChalkTexture.widthFactorAt(
        segmentStartSampleIndex.floor(),
      );
    }
    return widthPixels;
  }

  static Color _pickColor(List<Color> colors, double pathProgress) =>
      colors[(pathProgress * (colors.length - 1)).round()];

  /// 진행률별 색 표: 스타일 색(단색, 그라데이션)에 흰색 섞기, 단색이면 1단계
  static List<Color> _buildColorSteps(
    TrajectoryStyle style, {
    double whiteMixRatio = 0,
    bool isShadow = false,
  }) {
    final gradientEndColor = isShadow ? null : style.gradientEndColor;
    final stepCount = gradientEndColor == null ? 1 : _colorStepCount;
    return List<Color>.generate(stepCount, (stepIndex) {
      final pathProgress = stepCount == 1 ? 0.0 : stepIndex / (stepCount - 1);
      if (isShadow) {
        return _black;
      }
      return Color.lerp(
        gradientEndColor == null
            ? style.color
            : Color.lerp(style.color, gradientEndColor, pathProgress),
        _white,
        whiteMixRatio,
      )!;
    }, growable: false);
  }
}
