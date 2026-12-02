import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import 'bs_marker_label.dart';

/// 스크러버 그림: 전체 트랙 > 진행 부분 > 암시 눈금 > 강조 눈금 > 점 눈금 > 현재 위치 막대
/// 선택한 눈금은 더 크고 흰색 + glow(맥동), 선택 안 된 눈금은 작고 흐림
class BsScrubberPainter extends CustomPainter {
  BsScrubberPainter({
    required this.value,
    required this.markers,
    required this.emphasisMarkers,
    required this.emphasisLabels,
    required this.selectedEmphasisIndex,
    required this.hintMarkers,
    required this.selectedHintIndex,
    required this.dragEmphasis,
    required this.pulse,
  }) : super(repaint: Listenable.merge(<Listenable>[dragEmphasis, pulse]));

  static const double _trackHeight = 2;
  static const double _draggingTrackHeight = 6;
  static const double _markerRadius = 2.5;
  // 강조 눈금: 세로 길이(보통, 선택됨)와 굵기
  static const double _emphasisMarkerHeight = 12;
  static const double _selectedEmphasisMarkerHeight = 20;
  static const double _emphasisMarkerWidth = 2;
  static const double _selectedEmphasisMarkerWidth = 3;
  // 암시 눈금: 고리 반지름(보통, 선택됨)과 선 굵기
  static const double _hintMarkerRadius = 4;
  static const double _selectedHintMarkerRadius = 6;
  static const double _hintMarkerStrokeWidth = 1.5;
  // 현재 위치 막대: 가로, 세로, 모서리
  static const double _headWidth = 4;
  static const double _headHeight = 16;
  static const double _headCornerRadius = 2;

  static final Paint _inactivePaint = Paint()
    ..color = BsColors.trackInactive
    ..strokeCap = StrokeCap.round;
  static final Paint _activePaint = Paint()
    ..color = BsColors.trackActive
    ..strokeCap = StrokeCap.round;
  static final Paint _markerPaint = Paint()..color = BsColors.dotDim;
  static final Paint _emphasisMarkerPaint = Paint()
    ..color = BsColors.markerDim
    ..strokeCap = StrokeCap.round;
  static final Paint _selectedEmphasisMarkerPaint = Paint()
    ..color = BsColors.accent
    ..strokeCap = StrokeCap.round;
  static final Paint _hintMarkerPaint = Paint()
    ..color = BsColors.markerDim
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hintMarkerStrokeWidth;
  static final Paint _selectedHintMarkerPaint = Paint()
    ..color = BsColors.accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hintMarkerStrokeWidth;

  final double value;
  final List<double> markers;
  final List<double> emphasisMarkers;
  // 강조 눈금 옆 번호 (비어 있으면 표시 안 함)
  final List<String> emphasisLabels;
  final int? selectedEmphasisIndex;
  final List<double> hintMarkers;
  final int? selectedHintIndex;
  // 0: 기본 굵기, 1: 드래그 중 굵기
  final Animation<double> dragEmphasis;
  // 0..1 맥동 (선택 눈금 glow 세기)
  final Animation<double> pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final double trackHeight = lerpDouble(
      _trackHeight,
      _draggingTrackHeight,
      dragEmphasis.value,
    )!;
    final double centerY = size.height / 2;
    // 둥근 끝이 영역 밖으로 나가지 않게 안쪽으로
    final double startX = trackHeight / 2;
    final double endX = size.width - trackHeight / 2;
    if (endX <= startX) return;

    _inactivePaint.strokeWidth = trackHeight;
    _activePaint.strokeWidth = trackHeight;
    canvas.drawLine(
      Offset(startX, centerY),
      Offset(endX, centerY),
      _inactivePaint,
    );
    final double headX = lerpDouble(startX, endX, clampDouble(value, 0, 1))!;
    if (value > 0) {
      canvas.drawLine(
        Offset(startX, centerY),
        Offset(headX, centerY),
        _activePaint,
      );
    }
    double toTrackX(double marker) =>
        lerpDouble(startX, endX, clampDouble(marker, 0, 1))!;
    _paintHintMarkers(canvas, centerY, toTrackX);
    _paintEmphasisMarkers(canvas, centerY, toTrackX);
    for (final double marker in markers) {
      canvas.drawCircle(
        Offset(toTrackX(marker), centerY),
        _markerRadius,
        _markerPaint,
      );
    }
    _paintHead(canvas, headX, centerY);
  }

  void _paintHintMarkers(
    Canvas canvas,
    double centerY,
    double Function(double) toTrackX,
  ) {
    for (final (int hintIndex, double hintMarker) in hintMarkers.indexed) {
      final bool isSelected = hintIndex == selectedHintIndex;
      final Offset center = Offset(toTrackX(hintMarker), centerY);
      final double radius = isSelected
          ? _selectedHintMarkerRadius
          : _hintMarkerRadius;
      if (isSelected) _paintGlow(canvas, center, radius);
      canvas.drawCircle(
        center,
        radius,
        isSelected ? _selectedHintMarkerPaint : _hintMarkerPaint,
      );
    }
  }

  void _paintEmphasisMarkers(
    Canvas canvas,
    double centerY,
    double Function(double) toTrackX,
  ) {
    for (final (int emphasisIndex, double emphasisMarker)
        in emphasisMarkers.indexed) {
      final bool isSelected = emphasisIndex == selectedEmphasisIndex;
      final double halfHeight =
          (isSelected ? _selectedEmphasisMarkerHeight : _emphasisMarkerHeight) /
          2;
      final double emphasisX = toTrackX(emphasisMarker);
      final Offset top = Offset(emphasisX, centerY - halfHeight);
      final Offset bottom = Offset(emphasisX, centerY + halfHeight);
      if (isSelected) {
        _paintGlow(canvas, Offset(emphasisX, centerY), halfHeight);
      }
      final Paint paint = isSelected
          ? _selectedEmphasisMarkerPaint
          : _emphasisMarkerPaint;
      paint.strokeWidth = isSelected
          ? _selectedEmphasisMarkerWidth
          : _emphasisMarkerWidth;
      canvas.drawLine(top, bottom, paint);
      if (emphasisIndex < emphasisLabels.length) {
        BsMarkerLabel.paint(
          canvas,
          text: emphasisLabels[emphasisIndex],
          markerRightEdge: emphasisX + paint.strokeWidth / 2,
          centerY: centerY,
          color: paint.color,
        );
      }
    }
  }

  /// 선택 눈금 뒤 번짐: 맥동에 따라 약하게 <-> 강하게
  void _paintGlow(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = BsColors.accent.withValues(
          alpha: lerpDouble(
            BsGlow.markerRestAlpha,
            BsGlow.markerPeakAlpha,
            pulse.value,
          )!,
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          BsGlow.markerBlurRadius / 2,
        ),
    );
  }

  /// 현재 위치 막대 (glow 포함)
  void _paintHead(Canvas canvas, double headX, double centerY) {
    final RRect headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(headX, centerY),
        width: _headWidth,
        height: _headHeight,
      ),
      const Radius.circular(_headCornerRadius),
    );
    canvas.drawRRect(
      headRect,
      Paint()
        ..color = BsGlow.handleColor
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          BsGlow.handleBlurRadius / 2,
        ),
    );
    canvas.drawRRect(headRect, Paint()..color = BsColors.accent);
  }

  @override
  bool shouldRepaint(BsScrubberPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.selectedEmphasisIndex != selectedEmphasisIndex ||
        oldDelegate.selectedHintIndex != selectedHintIndex ||
        !listEquals(oldDelegate.emphasisMarkers, emphasisMarkers) ||
        !listEquals(oldDelegate.emphasisLabels, emphasisLabels) ||
        !listEquals(oldDelegate.hintMarkers, hintMarkers) ||
        !listEquals(oldDelegate.markers, markers);
  }
}
