import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_focus_brackets.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 점 손잡이 그림: 선택 점은 초점 괄호(가운데 비움), 선택 안 한 점은 어두운 테두리를 두른 흰 점
/// 선 끝 점은 착지 손잡이 (옅은 괄호, 처음 보일 때 맥동, 영상 밖·아래 판 뒤면 보이는 영역 안쪽에), 외삽 꼬리는 착지 점만 (#312)
/// 끄는 동안에는 끄는 점의 괄호만 넓게 벌어지고 나머지 점은 숨김 (#362). 크기는 배율로 나눠 화면상 일정
class EditorPointHandlePainter extends CustomPainter {
  EditorPointHandlePainter({
    required this.points,
    required this.selectedPointIndex,
    required this.isPointDragging,
    required this.dragEmphasis,
    required this.canvasZoom,
    required this.landingHintPulse,
    required this.isMirrored,
    this.landingPointIndex,
    this.hasHandle,
  }) : super(
         repaint: Listenable.merge(<Listenable>[
           isPointDragging,
           dragEmphasis,
           canvasZoom,
           landingHintPulse,
         ]),
       );

  static final Paint _dotPaint = Paint();

  final List<TrajectoryPoint> points;
  final int? selectedPointIndex;

  final ValueListenable<bool> isPointDragging;
  // 0: 놓인 상태, 1: 드래그 중 (괄호 벌어짐)
  final Animation<double> dragEmphasis;
  final ValueListenable<CanvasZoom> canvasZoom;

  // 착지 손잡이 맥동 (0: 없음, 0..1: 고리가 벌어지며 사라짐)
  final Animation<double> landingHintPulse;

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
    final CanvasViewTransform transform = CanvasViewTransform(
      viewportSize: size,
      zoom: canvasZoom.value,
      isMirrored: isMirrored,
    );
    final List<TrajectoryPoint> handlePoints = transform.toHandlePoints(
      points,
      landingIndex: landingPointIndex,
      edgeMarginPixels: BsSizes.handleHitRadius,
    );
    // 끄는 점 (타깃 편집은 선택 없이 착지 점)
    final int? draggedPointIndex = isPointDragging.value
        ? selectedPointIndex ?? landingPointIndex
        : null;
    for (int pointIndex = 0; pointIndex < handlePoints.length; pointIndex++) {
      // 화면 밖 점은 손잡이를 그리지 않음 (잡을 수 없는 곳에 뜨지 않게)
      if (!PointHandleGeometry.isInsideFrame(
            handlePoints[pointIndex].position,
          ) ||
          !transform.isInViewport(handlePoints[pointIndex].position) ||
          !(hasHandle?.call(pointIndex) ?? true) ||
          (draggedPointIndex != null && pointIndex != draggedPointIndex)) {
        continue;
      }
      final Offset center = PointHandleGeometry.toCanvasPosition(
        handlePoints[pointIndex].position,
        size,
      );
      final bool isSelected = pointIndex == selectedPointIndex;
      // 다른 점을 고른 동안은 착지 손잡이 괄호를 내려 선택 표시가 한 곳만 보이게
      final bool isLanding =
          pointIndex == landingPointIndex &&
          (selectedPointIndex == null || isSelected);
      if (!isSelected && !isLanding) {
        _paintDot(canvas, center, screenUnit);
        continue;
      }
      if (isLanding) _paintLandingHintPulse(canvas, center, screenUnit);
      _paintBrackets(
        canvas,
        center,
        screenUnit,
        color: isSelected ? BsColors.selectionRing : BsColors.handleDim,
        // 놓은 뒤 벌어진 괄호가 선택 점에서만 줄어들며 복귀
        emphasis: isSelected || draggedPointIndex != null
            ? dragEmphasis.value
            : 0,
      );
    }
  }

  void _paintBrackets(
    Canvas canvas,
    Offset center,
    double screenUnit, {
    required Color color,
    required double emphasis,
  }) {
    paintBsFocusBrackets(
      canvas,
      center: center,
      halfExtent:
          lerpDouble(
            BsSizes.handleBracketHalfExtent,
            BsSizes.dragBracketHalfExtent,
            emphasis,
          )! *
          screenUnit,
      armLength:
          lerpDouble(
            BsSizes.handleBracketArmLength,
            BsSizes.dragBracketArmLength,
            emphasis,
          )! *
          screenUnit,
      color: color,
      strokeWidth: BsSizes.focusBracketWidth * screenUnit,
      outlineWidth: BsSizes.handleOutlineWidth * screenUnit,
    );
  }

  /// 선택 안 한 점: 흰 점 (어두운 외곽선 먼저)
  void _paintDot(Canvas canvas, Offset center, double screenUnit) {
    _dotPaint.color = BsColors.handleOutline;
    canvas.drawCircle(
      center,
      (BsSizes.handleDotRadius + BsSizes.handleDotOutlineWidth) * screenUnit,
      _dotPaint,
    );
    _dotPaint.color = BsColors.selectionRing;
    canvas.drawCircle(center, BsSizes.handleDotRadius * screenUnit, _dotPaint);
  }

  /// 착지 손잡이 바깥으로 벌어지며 옅어지는 괄호 (끌 수 있다는 힌트)
  void _paintLandingHintPulse(Canvas canvas, Offset center, double screenUnit) {
    final double pulse = landingHintPulse.value;
    if (pulse <= 0 || pulse >= 1) return;
    _paintBrackets(
      canvas,
      center,
      screenUnit,
      color: BsColors.selectionRingSoft.withValues(
        alpha: BsColors.selectionRingSoft.a * (1 - pulse),
      ),
      emphasis: pulse,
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
