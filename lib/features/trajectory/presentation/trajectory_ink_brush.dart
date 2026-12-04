import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ground_fade_mask.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ink_colors.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_peak_color_paths.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 잉크 색조: base 스타일 색, brightCore 흰색을 섞은 심지, shadow 그림자 검정
enum TrajectoryInkTone { base, brightCore, shadow }

/// 잉크 붓: 보이는 구간을 스타일의 색, 굵기 변화, 원근, 선 끝 모양으로 그림
/// 굵기와 색이 일정하면 Path 한 번, 구간별로 다르면 선분을 겹쳐 이음매 제거
/// 지면 페이드는 층을 닫기 전 finishLayer에서 출발 구간을 지워 적용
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

  // 굵기·색이 바뀌는 선 조각 길이 (논리 픽셀): 짧을수록 굵기 변화가 매끄러움
  static const double _pieceLengthPixels = 4;
  // 한 번에 그리는 선 조각 수 상한 (긴 선은 조각을 길게)
  static const int _maximumPieceCount = 480;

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

  // 굵기와 색이 경로 전체에서 일정한지 여부
  bool get isUniform =>
      style.lineEnd == TrajectoryLineEnd.round &&
      style.gradientEndColor == null &&
      style.texture != TrajectoryTexture.chalk &&
      !_hasDepth;

  /// 지면 페이드(출발 구간 지우기) 때문에 별도 층이 필요한지 여부
  bool shouldDrawInSeparateLayer(TrajectoryVisiblePath visiblePath) =>
      _isGroundFadeVisible(visiblePath);

  /// 경로 진행률(0..1) > 그 위치의 스타일 색 (불투명)
  Color colorAt(double pathProgress) =>
      TrajectoryInkColors.pick(_baseColors, pathProgress.clamp(0.0, 1.0));

  /// 원근을 반영한 굵기 (최소 굵기 보장, 원래 굵기보다 굵어지지 않음)
  /// 출발점이 가장 굵고 경로 길이를 따라 끊김 없이 가늘어짐 (길이 비율 제곱: 출발 쪽 기울기 0 > 지면 페이드 구간에서 갑자기 얇아지지 않음)
  double depthWidthAt(
    TrajectoryVisiblePath visiblePath,
    double sampleIndex,
    double strokeWidthPixels,
  ) {
    if (!_hasDepth) {
      return strokeWidthPixels;
    }
    return math.max(
      strokeWidthPixels *
          TrajectoryDepth.widthFactorAt(
            style.depthLevel,
            math.pow(_lengthProgressOf(visiblePath, sampleIndex), 2).toDouble(),
          ),
      math.min(strokeWidthPixels, _minimumDepthWidthPixels),
    );
  }

  /// 표본 인덱스 > 출발점부터 잰 길이 비율 (0..1, 화면에서 균일하게 가늘어지게)
  double _lengthProgressOf(
    TrajectoryVisiblePath visiblePath,
    double sampleIndex,
  ) {
    final lengths = visiblePath.cumulativeLengthsPixels;
    final totalLengthPixels = lengths.isEmpty ? 0.0 : lengths.last;
    if (totalLengthPixels <= 0) {
      return 0;
    }
    return visiblePath.lengthPixelsAt(sampleIndex) / totalLengthPixels;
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

  /// 짧은 조각마다 굵기와 색을 정해 그림 (둥근 끝이 겹쳐 이음매 없음, 긴 선분도 나눠 굵기가 계단 없이 변함)
  void _drawVaryingSegments(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    List<Color> colors,
  ) {
    final points = visiblePath.points;
    final sampleIndexes = visiblePath.sampleIndexes;
    final visibleLengthPixels =
        visiblePath.lengthPixelsAt(sampleIndexes.last) -
        visiblePath.lengthPixelsAt(sampleIndexes.first);
    final pieceLengthPixels = math.max(
      _pieceLengthPixels,
      visibleLengthPixels / _maximumPieceCount,
    );
    _inkPaint.blendMode = BlendMode.srcOver;
    for (var pointIndex = 0; pointIndex < points.length - 1; pointIndex++) {
      final segmentStart = points[pointIndex];
      final segmentEnd = points[pointIndex + 1];
      final pieceCount = math.max(
        1,
        ((segmentEnd - segmentStart).distance / pieceLengthPixels).ceil(),
      );
      for (var pieceIndex = 0; pieceIndex < pieceCount; pieceIndex++) {
        _drawPiece(
          canvas,
          visiblePath,
          strokeWidthPixels,
          colors,
          pointIndex,
          pieceIndex / pieceCount,
          (pieceIndex + 1) / pieceCount,
        );
      }
    }
  }

  /// 선분(pointIndex > 다음 점)의 비율 구간 하나를 그 가운데 굵기·색으로 그림
  void _drawPiece(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    List<Color> colors,
    int pointIndex,
    double startRatio,
    double endRatio,
  ) {
    final points = visiblePath.points;
    final sampleIndexes = visiblePath.sampleIndexes;
    final startSampleIndex = sampleIndexes[pointIndex];
    final sampleSpan = sampleIndexes[pointIndex + 1] - startSampleIndex;
    final pieceStartSampleIndex = startSampleIndex + sampleSpan * startRatio;
    final pieceEndSampleIndex = startSampleIndex + sampleSpan * endRatio;
    final pieceMiddleSampleIndex =
        (pieceStartSampleIndex + pieceEndSampleIndex) / 2;
    _inkPaint
      ..color = TrajectoryInkColors.pick(
        colors,
        visiblePath.pathProgressAt(pieceMiddleSampleIndex),
      )
      ..strokeWidth = _segmentWidthAt(
        visiblePath,
        strokeWidthPixels,
        pieceMiddleSampleIndex,
        pieceStartSampleIndex,
        pieceEndSampleIndex,
      );
    canvas.drawLine(
      Offset.lerp(points[pointIndex], points[pointIndex + 1], startRatio)!,
      Offset.lerp(points[pointIndex], points[pointIndex + 1], endRatio)!,
      _inkPaint,
    );
  }

  /// 선분 굵기: 원근 > tapered 꼬리 > 분필 굵기 흔들림 순서로 적용
  double _segmentWidthAt(
    TrajectoryVisiblePath visiblePath,
    double strokeWidthPixels,
    double segmentMiddleSampleIndex,
    double segmentStartSampleIndex,
    double segmentEndSampleIndex,
  ) {
    var widthPixels = depthWidthAt(
      visiblePath,
      segmentMiddleSampleIndex,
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
}
