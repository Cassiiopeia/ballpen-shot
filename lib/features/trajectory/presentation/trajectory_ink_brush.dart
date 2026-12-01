import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_chalk_texture.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 잉크 색조: base 스타일 색, brightCore 흰색을 섞은 심지, shadow 그림자 검정
enum TrajectoryInkTone { base, brightCore, shadow }

/// 잉크 붓: 보이는 구간을 스타일의 색, 굵기 변화, 선 끝 모양으로 그림
/// 굵기와 색이 일정하면 Path 한 번, 구간별로 다르면 선분을 겹쳐 이음매 제거
class TrajectoryInkBrush {
  TrajectoryInkBrush(this.style)
    : _baseColors = _buildColorSteps(style, whiteMixRatio: 0),
      _brightCoreColors = _buildColorSteps(
        style,
        whiteMixRatio: _brightCoreWhiteMixRatio,
      );

  // 그라데이션을 나누는 색 단계 수
  static const int _gradientStepCount = 64;

  // 밝은 심지에 섞는 흰색 비율
  static const double _brightCoreWhiteMixRatio = 0.78;

  // tapered 꼬리 끝 굵기 배율 (머리 쪽 1배)
  static const double _taperedTailWidthFactor = 0.15;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _black = Color.from(alpha: 1, red: 0, green: 0, blue: 0);
  static const List<Color> _shadowColors = <Color>[_black];

  final TrajectoryStyle style;
  final List<Color> _baseColors;
  final List<Color> _brightCoreColors;
  final Paint _inkPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;

  // 굵기와 색이 경로 전체에서 일정한지 여부
  bool get isUniform =>
      style.lineEnd == TrajectoryLineEnd.round &&
      style.gradientEndColor == null &&
      style.texture != TrajectoryTexture.chalk;

  /// 경로 진행률(0..1) > 그 위치의 스타일 색
  Color colorAt(double pathProgress) =>
      _pickColor(_baseColors, pathProgress.clamp(0.0, 1.0));

  /// 보이는 구간 그리기 (opacity는 굵기와 색이 일정한 경우에만 1 미만 허용)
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
      _inkPaint
        ..color = opacity < 1
            ? color.withValues(alpha: color.a * opacity)
            : color
        ..strokeWidth = strokeWidthPixels;
      canvas.drawPath(visiblePath.path, _inkPaint);
      return;
    }
    _drawVaryingSegments(canvas, visiblePath, strokeWidthPixels, colors);
  }

  /// 선분마다 굵기와 색을 정해 그림 (끝 모양이 겹쳐 이음매가 보이지 않음)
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

    for (var pointIndex = 0; pointIndex < points.length - 1; pointIndex++) {
      final segmentStartSampleIndex = sampleIndexes[pointIndex];
      final segmentEndSampleIndex = sampleIndexes[pointIndex + 1];
      var widthFactor = 1.0;
      if (isTapered && visibleSampleRange > 0) {
        final headwardFraction =
            (segmentEndSampleIndex - tailSampleIndex) / visibleSampleRange;
        widthFactor =
            _taperedTailWidthFactor +
            (1 - _taperedTailWidthFactor) * headwardFraction;
      }
      if (isChalk) {
        widthFactor *= TrajectoryChalkTexture.widthFactorAt(
          segmentStartSampleIndex.floor(),
        );
      }
      final segmentMiddleProgress = visiblePath.pathProgressAt(
        (segmentStartSampleIndex + segmentEndSampleIndex) / 2,
      );
      _inkPaint
        ..color = _pickColor(colors, segmentMiddleProgress)
        ..strokeWidth = strokeWidthPixels * widthFactor;
      canvas.drawLine(points[pointIndex], points[pointIndex + 1], _inkPaint);
    }
  }

  static Color _pickColor(List<Color> colors, double pathProgress) =>
      colors[(pathProgress * (colors.length - 1)).round()];

  /// 스타일 색(단색 1단계, 그라데이션 여러 단계)에 흰색을 섞은 색 표
  static List<Color> _buildColorSteps(
    TrajectoryStyle style, {
    required double whiteMixRatio,
  }) {
    final gradientEndColor = style.gradientEndColor;
    final stepCount = gradientEndColor == null ? 1 : _gradientStepCount;
    return List<Color>.generate(stepCount, (stepIndex) {
      final stepColor = gradientEndColor == null
          ? style.color
          : Color.lerp(
              style.color,
              gradientEndColor,
              stepIndex / (stepCount - 1),
            )!;
      return Color.lerp(stepColor, _white, whiteMixRatio)!;
    }, growable: false);
  }
}
