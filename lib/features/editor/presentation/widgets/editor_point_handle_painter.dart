import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 점 손잡이 그림: 속이 빈 고리(밝은 테두리 + 어두운 외곽선) + 작은 가운데 점
/// 선택 점은 비선택보다 큰 고리·굵은 선·진한 흰색 + glow, 비선택 점은 흐린 흰 고리
/// 드래그 중인 점은 바깥에 확대 링이 벌어짐. 크기는 배율로 나눠 화면상 일정
class EditorPointHandlePainter extends CustomPainter {
  EditorPointHandlePainter({
    required this.points,
    required this.selectedPointIndex,
    required this.dragEmphasis,
    required this.canvasZoom,
  }) : super(repaint: Listenable.merge(<Listenable>[dragEmphasis, canvasZoom]));

  static final Paint _outlinePaint = Paint()..color = BsColors.handleOutline;
  static final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  static final Paint _centerDotPaint = Paint();

  final List<TrajectoryPoint> points;
  final int? selectedPointIndex;

  // 0: 놓인 상태, 1: 드래그 중
  final Animation<double> dragEmphasis;
  final ValueListenable<CanvasZoom> canvasZoom;

  @override
  void paint(Canvas canvas, Size size) {
    // 화면 길이 > 캔버스 길이
    final double screenUnit = 1 / canvasZoom.value.scale;
    for (int pointIndex = 0; pointIndex < points.length; pointIndex++) {
      // 화면 밖 점은 손잡이를 그리지 않음 (잡을 수 없는 곳에 뜨지 않게)
      if (!PointHandleGeometry.isInsideFrame(points[pointIndex].position)) {
        continue;
      }
      final Offset center = PointHandleGeometry.toCanvasPosition(
        points[pointIndex].position,
        size,
      );
      final bool isSelected = pointIndex == selectedPointIndex;
      if (isSelected) _paintSelectedGlow(canvas, center, screenUnit);
      _paintHandle(
        canvas,
        center,
        screenUnit,
        ringColor: isSelected ? BsColors.accent : BsColors.handleRingDim,
        ringRadius: isSelected
            ? BsSizes.selectedHandleRadius
            : BsSizes.handleRadius,
        strokeWidth: isSelected
            ? BsSizes.selectedHandleStrokeWidth
            : BsSizes.handleStrokeWidth,
        centerDotRadius: isSelected
            ? BsSizes.selectedHandleCenterDotRadius
            : BsSizes.handleCenterDotRadius,
      );
      if (isSelected) _paintDragRing(canvas, center, screenUnit);
    }
  }

  /// 고리와 가운데 점 (어두운 외곽선을 먼저 깔아 밝은 배경에서도 구분)
  void _paintHandle(
    Canvas canvas,
    Offset center,
    double screenUnit, {
    required Color ringColor,
    required double ringRadius,
    required double strokeWidth,
    required double centerDotRadius,
  }) {
    final double scaledRingRadius = ringRadius * screenUnit;
    final double scaledCenterDotRadius = centerDotRadius * screenUnit;
    final double outlineWidth = BsSizes.handleOutlineWidth * screenUnit;
    _outlinePaint
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          (strokeWidth + BsSizes.handleOutlineWidth * 2) * screenUnit;
    canvas.drawCircle(center, scaledRingRadius, _outlinePaint);
    _outlinePaint.style = PaintingStyle.fill;
    canvas.drawCircle(
      center,
      scaledCenterDotRadius + outlineWidth,
      _outlinePaint,
    );

    _ringPaint
      ..color = ringColor
      ..strokeWidth = strokeWidth * screenUnit;
    _centerDotPaint.color = ringColor;
    canvas.drawCircle(center, scaledRingRadius, _ringPaint);
    canvas.drawCircle(center, scaledCenterDotRadius, _centerDotPaint);
  }

  /// 선택한 점 뒤 빛 번짐 (고리 바깥으로 번짐)
  void _paintSelectedGlow(Canvas canvas, Offset center, double screenUnit) {
    canvas.drawCircle(
      center,
      BsSizes.selectedHandleRadius * screenUnit,
      Paint()
        ..color = BsGlow.handleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = BsSizes.selectedHandleStrokeWidth * screenUnit
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          BsGlow.handleBlurRadius * screenUnit / 2,
        ),
    );
  }

  void _paintDragRing(Canvas canvas, Offset center, double screenUnit) {
    final double emphasis = dragEmphasis.value;
    if (emphasis <= 0) return;
    _ringPaint
      ..color = BsColors.selectionRing.withValues(alpha: emphasis)
      ..strokeWidth = BsSizes.handleStrokeWidth * screenUnit;
    canvas.drawCircle(
      center,
      lerpDouble(
            BsSizes.handleRadius,
            BsSizes.handleDragRingRadius,
            emphasis,
          )! *
          screenUnit,
      _ringPaint,
    );
  }

  @override
  bool shouldRepaint(EditorPointHandlePainter oldDelegate) {
    return !identical(oldDelegate.points, points) ||
        oldDelegate.selectedPointIndex != selectedPointIndex;
  }
}
