import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 점 손잡이 그림: 속이 빈 고리(밝은 테두리 + 어두운 외곽선) + 작은 가운데 점
/// 선택 점은 비선택보다 큰 고리·굵은 선·진한 흰색 + glow, 비선택 점은 흐린 흰 고리
/// 드래그 중인 점은 바깥에 확대 링이 벌어짐. 크기는 배율로 나눠 화면상 일정
/// 선 끝 점은 착지 손잡이 (가운데 점 없는 큰 고리, 처음 보일 때 맥동, 영상 밖·아래 판 뒤면 보이는 영역 안쪽에), 외삽 꼬리는 착지 점만 (#312)
class EditorPointHandlePainter extends CustomPainter {
  EditorPointHandlePainter({
    required this.points,
    required this.selectedPointIndex,
    required this.dragEmphasis,
    required this.canvasZoom,
    required this.landingHintPulse,
    required this.bottomPanelTop,
    required this.isMirrored,
    this.landingPointIndex,
    this.hasHandle,
  }) : super(
         repaint: Listenable.merge(<Listenable>[
           dragEmphasis,
           canvasZoom,
           landingHintPulse,
           bottomPanelTop,
         ]),
       );

  static final Paint _outlinePaint = Paint()..color = BsColors.handleOutline;
  static final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  static final Paint _centerDotPaint = Paint();

  final List<TrajectoryPoint> points;
  final int? selectedPointIndex;

  // 0: 놓인 상태, 1: 드래그 중
  final Animation<double> dragEmphasis;
  final ValueListenable<CanvasZoom> canvasZoom;

  // 착지 손잡이 맥동 (0: 없음, 0..1: 고리가 벌어지며 사라짐)
  final Animation<double> landingHintPulse;

  // 아래 유리 판 위 가장자리 y (뷰포트 기준)
  final ValueListenable<double> bottomPanelTop;
  final bool isMirrored;

  // 끌어 옮길 착지 점 번호 (null: 없음)
  final int? landingPointIndex;

  // 손잡이를 그릴 점 (null: 전부)
  final bool Function(int pointIndex)? hasHandle;

  @override
  void paint(Canvas canvas, Size size) {
    // 화면 길이 > 캔버스 길이
    final double screenUnit = 1 / canvasZoom.value.scale;
    // 캔버스 크기 = 확대 전 뷰포트 크기
    final List<TrajectoryPoint> handlePoints =
        CanvasViewTransform(
          viewportSize: size,
          zoom: canvasZoom.value,
          isMirrored: isMirrored,
        ).toHandlePoints(
          points,
          landingIndex: landingPointIndex,
          visibleBottom: bottomPanelTop.value,
          edgeMarginPixels: BsSizes.touchTarget / 2,
        );
    for (int pointIndex = 0; pointIndex < handlePoints.length; pointIndex++) {
      // 화면 밖 점은 손잡이를 그리지 않음 (잡을 수 없는 곳에 뜨지 않게)
      if (!PointHandleGeometry.isInsideFrame(
            handlePoints[pointIndex].position,
          ) ||
          !(hasHandle?.call(pointIndex) ?? true)) {
        continue;
      }
      final Offset center = PointHandleGeometry.toCanvasPosition(
        handlePoints[pointIndex].position,
        size,
      );
      final bool isSelected = pointIndex == selectedPointIndex;
      final bool isLanding = pointIndex == landingPointIndex;
      final bool isEmphasized = isSelected || isLanding;
      if (isSelected) _paintSelectedGlow(canvas, center, screenUnit);
      if (isLanding) _paintLandingHintPulse(canvas, center, screenUnit);
      _paintHandle(
        canvas,
        center,
        screenUnit,
        ringColor: isEmphasized ? BsColors.accent : BsColors.handleRingDim,
        ringRadius: isEmphasized
            ? BsSizes.selectedHandleRadius
            : BsSizes.handleRadius,
        strokeWidth: isEmphasized
            ? BsSizes.selectedHandleStrokeWidth
            : BsSizes.handleStrokeWidth,
        centerDotRadius: isLanding
            ? 0
            : isSelected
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
    _ringPaint
      ..color = ringColor
      ..strokeWidth = strokeWidth * screenUnit;
    canvas.drawCircle(center, scaledRingRadius, _ringPaint);
    // 가운데 점 (반지름 0이면 속이 빈 고리만)
    if (centerDotRadius <= 0) return;
    _outlinePaint.style = PaintingStyle.fill;
    canvas.drawCircle(
      center,
      scaledCenterDotRadius + outlineWidth,
      _outlinePaint,
    );
    _centerDotPaint.color = ringColor;
    canvas.drawCircle(center, scaledCenterDotRadius, _centerDotPaint);
  }

  /// 착지 손잡이 바깥으로 벌어지며 옅어지는 고리 (끌 수 있다는 힌트)
  void _paintLandingHintPulse(Canvas canvas, Offset center, double screenUnit) {
    final double pulse = landingHintPulse.value;
    if (pulse <= 0 || pulse >= 1) return;
    _ringPaint
      ..color = BsColors.selectionRingSoft.withValues(
        alpha: BsColors.selectionRingSoft.a * (1 - pulse),
      )
      ..strokeWidth = BsSizes.handleStrokeWidth * screenUnit;
    canvas.drawCircle(
      center,
      lerpDouble(
            BsSizes.selectedHandleRadius,
            BsSizes.handleDragRingRadius,
            pulse,
          )! *
          screenUnit,
      _ringPaint,
    );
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
        oldDelegate.selectedPointIndex != selectedPointIndex ||
        oldDelegate.landingPointIndex != landingPointIndex ||
        oldDelegate.isMirrored != isMirrored;
  }
}
