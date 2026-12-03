import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_marker_label.dart';

/// 눈금자 그림: 작은·큰 눈금(+ 초 숫자) > 점 > 암시 고리 > 강조 마름모(+ 번호) > 가운데 고정 위치 선
/// 프레임 f의 가로 위치 = 가운데 + (f - 현재 프레임) * 프레임 폭, 양쪽 끝으로 갈수록 흐려짐
class BsTimelineRulerPainter extends CustomPainter {
  BsTimelineRulerPainter({
    required this.frame,
    required this.framesPerSecond,
    required this.totalFrameCount,
    required this.emphasisFrames,
    required this.emphasisLabels,
    required this.selectedEmphasisIndex,
    required this.hintFrames,
    required this.selectedHintIndex,
    required this.dotFrames,
    required this.selectedDotIndex,
    required this.pulse,
  }) : super(repaint: pulse);

  // 작은 눈금 간격(프레임), 큰 눈금은 0.5초마다
  static const int _minorTickFrameInterval = 2;
  static const double _minorTickHeight = 10;
  static const double _majorTickHeight = 18;
  static const double _tickTop = 12;
  static const double _tickWidth = 1;
  // 가장자리 흐려짐이 시작하는 가운데 기준 거리 비율
  static const double _fadeStartFraction = 0.6;
  // 표시 위치(위에서부터)와 크기
  static const double _emphasisCenterY = 6;
  static const double _emphasisHalfSize = 4.5;
  static const double _selectedEmphasisHalfSize = 6;
  static const double _hintRadius = 4.5;
  static const double _selectedHintRadius = 6;
  static const double _hintStrokeWidth = 1.5;
  static const double _dotCenterY = 36;
  static const double _dotRadius = 2.5;
  static const double _selectedDotRadius = 3.5;
  // 현재 위치 선
  static const double _headWidth = 2;
  static const double _headBottomInset = 6;
  static const double _labelTop = 31;

  final double frame;
  final int framesPerSecond;
  final int totalFrameCount;
  final List<int> emphasisFrames;
  // 강조 마름모 옆 번호 (비어 있으면 표시 안 함)
  final List<String> emphasisLabels;
  final int? selectedEmphasisIndex;
  final List<int> hintFrames;
  final int? selectedHintIndex;
  final List<int> dotFrames;
  final int? selectedDotIndex;
  // 0..1 맥동 (선택 표시 glow 세기)
  final Animation<double> pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final double centerX = size.width / 2;
    double toX(num targetFrame) =>
        centerX + (targetFrame - frame) * BsSizes.rulerFramePixels;
    // 가장자리 흐려짐 배율 (1: 선명, 0: 사라짐)
    double toFade(double x) {
      final double distanceFraction = (x - centerX).abs() / centerX;
      return clampDouble(
        1 - (distanceFraction - _fadeStartFraction) / (1 - _fadeStartFraction),
        0,
        1,
      );
    }

    _paintTicks(canvas, size, toX, toFade);
    _paintDots(canvas, toX, toFade);
    _paintHints(canvas, toX, toFade);
    _paintEmphasis(canvas, toX, toFade);
    _paintHead(canvas, size, centerX);
  }

  /// 시야에 들어오는 프레임 범위 (영상 길이 안쪽으로 제한)
  (int, int) _visibleFrameRange(double halfWidth) {
    final double halfFrameSpan = halfWidth / BsSizes.rulerFramePixels + 1;
    return (
      math.max(0, (frame - halfFrameSpan).floor()),
      math.min(totalFrameCount, (frame + halfFrameSpan).ceil()),
    );
  }

  void _paintTicks(
    Canvas canvas,
    Size size,
    double Function(num) toX,
    double Function(double) toFade,
  ) {
    final (int firstFrame, int lastFrame) = _visibleFrameRange(size.width / 2);
    final int majorTickFrameInterval = framesPerSecond ~/ 2;
    final Paint tickPaint = Paint()..strokeWidth = _tickWidth;
    for (int tickFrame = firstFrame; tickFrame <= lastFrame; tickFrame++) {
      if (tickFrame % _minorTickFrameInterval != 0) continue;
      final bool isMajor = tickFrame % majorTickFrameInterval == 0;
      final double x = toX(tickFrame);
      final double fade = toFade(x);
      if (fade <= 0) continue;
      tickPaint.color = (isMajor ? BsColors.rulerTickMajor : BsColors.rulerTick)
          .withValues(
            alpha:
                (isMajor ? BsColors.rulerTickMajor : BsColors.rulerTick).a *
                fade,
          );
      canvas.drawLine(
        Offset(x, _tickTop),
        Offset(x, _tickTop + (isMajor ? _majorTickHeight : _minorTickHeight)),
        tickPaint,
      );
      if (isMajor) _paintSecondLabel(canvas, x, tickFrame, fade);
    }
  }

  /// 큰 눈금 아래 초 숫자 (예: 12.5)
  void _paintSecondLabel(Canvas canvas, double x, int tickFrame, double fade) {
    final TextPainter labelPainter = TextPainter(
      text: TextSpan(
        text: (tickFrame / framesPerSecond).toStringAsFixed(1),
        style: BsTypography.caption.copyWith(
          color: BsColors.rulerLabel.withValues(alpha: fade),
          fontFeatures: BsTypography.timecode.fontFeatures,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    labelPainter.paint(canvas, Offset(x - labelPainter.width / 2, _labelTop));
  }

  void _paintDots(
    Canvas canvas,
    double Function(num) toX,
    double Function(double) toFade,
  ) {
    for (final (int dotIndex, int dotFrame) in dotFrames.indexed) {
      final double x = toX(dotFrame);
      final double fade = toFade(x);
      if (fade <= 0) continue;
      final bool isSelected = dotIndex == selectedDotIndex;
      final Offset center = Offset(x, _dotCenterY);
      if (isSelected) _paintGlow(canvas, center, _selectedDotRadius, fade);
      canvas.drawCircle(
        center,
        isSelected ? _selectedDotRadius : _dotRadius,
        Paint()
          ..color = (isSelected ? BsColors.accent : BsColors.dotDim).withValues(
            alpha: (isSelected ? 1 : BsColors.dotDim.a) * fade,
          ),
      );
    }
  }

  void _paintHints(
    Canvas canvas,
    double Function(num) toX,
    double Function(double) toFade,
  ) {
    for (final (int hintIndex, int hintFrame) in hintFrames.indexed) {
      final double x = toX(hintFrame);
      final double fade = toFade(x);
      if (fade <= 0) continue;
      final bool isSelected = hintIndex == selectedHintIndex;
      final Offset center = Offset(x, _emphasisCenterY);
      final double radius = isSelected ? _selectedHintRadius : _hintRadius;
      if (isSelected) _paintGlow(canvas, center, radius, fade);
      // 속을 검정으로 비워 눈금이 비치지 않게
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = BsColors.background.withValues(alpha: fade),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _hintStrokeWidth
          ..color = (isSelected ? BsColors.accent : BsColors.markerDim)
              .withValues(
                alpha: (isSelected ? 1 : BsColors.markerDim.a) * fade,
              ),
      );
    }
  }

  void _paintEmphasis(
    Canvas canvas,
    double Function(num) toX,
    double Function(double) toFade,
  ) {
    for (final (int emphasisIndex, int emphasisFrame)
        in emphasisFrames.indexed) {
      final double x = toX(emphasisFrame);
      final double fade = toFade(x);
      if (fade <= 0) continue;
      final bool isSelected = emphasisIndex == selectedEmphasisIndex;
      final double halfSize = isSelected
          ? _selectedEmphasisHalfSize
          : _emphasisHalfSize;
      final Offset center = Offset(x, _emphasisCenterY);
      if (isSelected) _paintGlow(canvas, center, halfSize, fade);
      final Path diamond = Path()
        ..moveTo(x, center.dy - halfSize)
        ..lineTo(x + halfSize, center.dy)
        ..lineTo(x, center.dy + halfSize)
        ..lineTo(x - halfSize, center.dy)
        ..close();
      final Color markerColor =
          (isSelected ? BsColors.accent : BsColors.markerDim).withValues(
            alpha: (isSelected ? 1 : BsColors.markerDim.a) * fade,
          );
      canvas.drawPath(diamond, Paint()..color = markerColor);
      if (emphasisIndex < emphasisLabels.length) {
        BsMarkerLabel.paint(
          canvas,
          text: emphasisLabels[emphasisIndex],
          markerRightEdge: x + halfSize,
          centerY: center.dy,
          color: markerColor,
        );
      }
    }
  }

  /// 선택 표시 뒤 번짐: 맥동에 따라 약하게 <-> 강하게
  void _paintGlow(Canvas canvas, Offset center, double radius, double fade) {
    final double alpha =
        lerpDouble(
          BsGlow.markerRestAlpha,
          BsGlow.markerPeakAlpha,
          pulse.value,
        )! *
        fade;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = BsColors.accent.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          BsGlow.markerBlurRadius / 2,
        ),
    );
  }

  /// 가운데 고정 현재 위치 선 (glow 포함)
  void _paintHead(Canvas canvas, Size size, double centerX) {
    final Rect headRect = Rect.fromLTRB(
      centerX - _headWidth / 2,
      0,
      centerX + _headWidth / 2,
      size.height - _headBottomInset,
    );
    canvas.drawRect(
      headRect,
      Paint()
        ..color = BsGlow.handleColor
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          BsGlow.handleBlurRadius / 2,
        ),
    );
    canvas.drawRect(headRect, Paint()..color = BsColors.accent);
  }

  @override
  bool shouldRepaint(BsTimelineRulerPainter oldDelegate) {
    return oldDelegate.frame != frame ||
        oldDelegate.framesPerSecond != framesPerSecond ||
        oldDelegate.totalFrameCount != totalFrameCount ||
        oldDelegate.selectedEmphasisIndex != selectedEmphasisIndex ||
        oldDelegate.selectedHintIndex != selectedHintIndex ||
        oldDelegate.selectedDotIndex != selectedDotIndex ||
        !listEquals(oldDelegate.emphasisFrames, emphasisFrames) ||
        !listEquals(oldDelegate.emphasisLabels, emphasisLabels) ||
        !listEquals(oldDelegate.hintFrames, hintFrames) ||
        !listEquals(oldDelegate.dotFrames, dotFrames);
  }
}
