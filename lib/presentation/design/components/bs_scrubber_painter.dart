import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';

/// 스크러버 그림: 전체 트랙 > 진행 부분 > 암시 눈금 > 강조 눈금 > 점 눈금
class BsScrubberPainter extends CustomPainter {
  BsScrubberPainter({
    required this.value,
    required this.markers,
    required this.emphasisMarkers,
    required this.selectedEmphasisIndex,
    required this.hintMarkers,
    required this.selectedHintIndex,
    required this.dragEmphasis,
  }) : super(repaint: dragEmphasis);

  static const double _trackHeight = 4;
  static const double _draggingTrackHeight = 8;
  static const double _markerRadius = 2.5;
  // 강조 눈금: 세로 길이(보통, 선택됨)와 굵기
  static const double _emphasisMarkerHeight = 14;
  static const double _selectedEmphasisMarkerHeight = 22;
  static const double _emphasisMarkerWidth = 2.5;
  // 암시 눈금: 고리 반지름(보통, 선택됨)과 선 굵기
  static const double _hintMarkerRadius = 4;
  static const double _selectedHintMarkerRadius = 6;
  static const double _hintMarkerStrokeWidth = 1.5;

  static final Paint _inactivePaint = Paint()
    ..color = BsColors.trackInactive
    ..strokeCap = StrokeCap.round;
  static final Paint _activePaint = Paint()
    ..color = BsColors.trackActive
    ..strokeCap = StrokeCap.round;
  static final Paint _markerPaint = Paint()..color = BsColors.accent;
  static final Paint _emphasisMarkerPaint = Paint()
    ..color = BsColors.trackActive
    ..strokeWidth = _emphasisMarkerWidth
    ..strokeCap = StrokeCap.round;
  static final Paint _selectedEmphasisMarkerPaint = Paint()
    ..color = BsColors.accent
    ..strokeWidth = _emphasisMarkerWidth
    ..strokeCap = StrokeCap.round;
  static final Paint _hintMarkerPaint = Paint()
    ..color = BsColors.trackActive
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hintMarkerStrokeWidth;

  final double value;
  final List<double> markers;
  final List<double> emphasisMarkers;
  final int? selectedEmphasisIndex;
  final List<double> hintMarkers;
  final int? selectedHintIndex;
  // 0: 기본 굵기, 1: 드래그 중 굵기
  final Animation<double> dragEmphasis;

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
    if (value > 0) {
      canvas.drawLine(
        Offset(startX, centerY),
        Offset(lerpDouble(startX, endX, value)!, centerY),
        _activePaint,
      );
    }
    double toTrackX(double marker) =>
        lerpDouble(startX, endX, clampDouble(marker, 0, 1))!;
    for (final (int hintIndex, double hintMarker) in hintMarkers.indexed) {
      canvas.drawCircle(
        Offset(toTrackX(hintMarker), centerY),
        hintIndex == selectedHintIndex
            ? _selectedHintMarkerRadius
            : _hintMarkerRadius,
        _hintMarkerPaint,
      );
    }
    for (final (int emphasisIndex, double emphasisMarker)
        in emphasisMarkers.indexed) {
      final bool isSelected = emphasisIndex == selectedEmphasisIndex;
      final double halfHeight =
          (isSelected ? _selectedEmphasisMarkerHeight : _emphasisMarkerHeight) /
          2;
      final double emphasisX = toTrackX(emphasisMarker);
      canvas.drawLine(
        Offset(emphasisX, centerY - halfHeight),
        Offset(emphasisX, centerY + halfHeight),
        isSelected ? _selectedEmphasisMarkerPaint : _emphasisMarkerPaint,
      );
    }
    for (final double marker in markers) {
      final double markerX = lerpDouble(
        startX,
        endX,
        clampDouble(marker, 0, 1),
      )!;
      canvas.drawCircle(Offset(markerX, centerY), _markerRadius, _markerPaint);
    }
  }

  @override
  bool shouldRepaint(BsScrubberPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.selectedEmphasisIndex != selectedEmphasisIndex ||
        oldDelegate.selectedHintIndex != selectedHintIndex ||
        !listEquals(oldDelegate.emphasisMarkers, emphasisMarkers) ||
        !listEquals(oldDelegate.hintMarkers, hintMarkers) ||
        !listEquals(oldDelegate.markers, markers);
  }
}
