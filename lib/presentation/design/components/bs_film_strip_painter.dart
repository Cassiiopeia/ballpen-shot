import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';

/// 필름 위 표시 (필름 좌표, 필름과 함께 움직임): 타구 구간 띠 > 후보 고리 > 타구 요점 점 > 자르기로 빠지는 구간 막 > 조절 구간(위아래 선 + 양 끝 손잡이)
class BsFilmStripPainter extends CustomPainter {
  const BsFilmStripPainter({
    required this.bands,
    required this.markers,
    required this.hintMarkers,
    required this.selectedHintIndex,
    this.range,
    this.keptRange,
  });

  // 띠 위아래 굵기, 점 반지름, 고리 반지름(보통, 선택됨)과 선 굵기
  static const double _bandHeight = 4;
  static const double _markerRadius = 2.5;
  static const double _hintMarkerRadius = 4;
  static const double _selectedHintMarkerRadius = 6;
  static const double _hintMarkerStrokeWidth = 1.5;
  // 조절 구간 손잡이 폭, 모서리
  static const double _rangeHandleWidth = 8;
  static const double _rangeHandleRadius = 3;

  static final Paint _bandPaint = Paint()..color = BsColors.filmFlightBand;
  static final Paint _bandEdgePaint = Paint()..color = BsColors.accent;
  static final Paint _rangePaint = Paint()..color = BsColors.filmRange;
  static final Paint _scrimPaint = Paint()..color = BsColors.filmTrimScrim;
  static final Paint _markerPaint = Paint()..color = BsColors.accent;
  static final Paint _hintMarkerPaint = Paint()
    ..color = BsColors.markerDim
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hintMarkerStrokeWidth;
  static final Paint _selectedHintMarkerPaint = Paint()
    ..color = BsColors.accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hintMarkerStrokeWidth;

  // 타구 구간 (0..1 시작·끝)
  final List<(double, double)> bands;
  // 타구 요점 (0..1)
  final List<double> markers;
  final List<double> hintMarkers;
  final int? selectedHintIndex;
  // 손잡이로 조절하는 구간 (0..1 시작·끝)
  final (double, double)? range;
  // 남기는 구간 (0..1 시작·끝), 밖을 어둡게 덮음
  final (double, double)? keptRange;

  @override
  void paint(Canvas canvas, Size size) {
    double toX(double progress) => clampDouble(progress, 0, 1) * size.width;
    // 띠: 필름 전체를 밝게 덮고 위아래 끝에 흰 선 (출발·착지 구간이 한눈에)
    for (final (double start, double end) in bands) {
      final Rect band = Rect.fromLTRB(toX(start), 0, toX(end), size.height);
      canvas.drawRect(band, _bandPaint);
      canvas.drawRect(
        Rect.fromLTWH(band.left, 0, band.width, _bandHeight / 2),
        _bandEdgePaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          band.left,
          size.height - _bandHeight / 2,
          band.width,
          _bandHeight / 2,
        ),
        _bandEdgePaint,
      );
    }
    final double centerY = size.height / 2;
    for (final (int hintIndex, double hintMarker) in hintMarkers.indexed) {
      final bool isSelected = hintIndex == selectedHintIndex;
      canvas.drawCircle(
        Offset(toX(hintMarker), centerY),
        isSelected ? _selectedHintMarkerRadius : _hintMarkerRadius,
        isSelected ? _selectedHintMarkerPaint : _hintMarkerPaint,
      );
    }
    for (final double marker in markers) {
      canvas.drawCircle(
        Offset(toX(marker), size.height - _bandHeight),
        _markerRadius,
        _markerPaint,
      );
    }
    if (keptRange case (final double start, final double end)) {
      canvas
        ..drawRect(Rect.fromLTRB(0, 0, toX(start), size.height), _scrimPaint)
        ..drawRect(
          Rect.fromLTRB(toX(end), 0, size.width, size.height),
          _scrimPaint,
        )
        ..drawRect(
          Rect.fromLTRB(toX(start), 0, toX(end), _bandHeight / 2),
          _rangePaint,
        )
        ..drawRect(
          Rect.fromLTRB(
            toX(start),
            size.height - _bandHeight / 2,
            toX(end),
            size.height,
          ),
          _rangePaint,
        );
    }
    if (range case (final double start, final double end)) {
      _paintRange(canvas, size, toX(start), toX(end));
    }
  }

  /// 조절 구간: 위아래 선 + 안쪽으로 붙는 양 끝 손잡이
  void _paintRange(Canvas canvas, Size size, double left, double right) {
    canvas
      ..drawRect(Rect.fromLTRB(left, 0, right, _bandHeight / 2), _rangePaint)
      ..drawRect(
        Rect.fromLTRB(left, size.height - _bandHeight / 2, right, size.height),
        _rangePaint,
      );
    for (final double handleLeft in <double>[left, right - _rangeHandleWidth]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(handleLeft, 0, _rangeHandleWidth, size.height),
          const Radius.circular(_rangeHandleRadius),
        ),
        _rangePaint,
      );
    }
  }

  @override
  bool shouldRepaint(BsFilmStripPainter oldDelegate) =>
      !listEquals(oldDelegate.bands, bands) ||
      !listEquals(oldDelegate.markers, markers) ||
      !listEquals(oldDelegate.hintMarkers, hintMarkers) ||
      oldDelegate.selectedHintIndex != selectedHintIndex ||
      oldDelegate.range != range ||
      oldDelegate.keptRange != keptRange;
}
