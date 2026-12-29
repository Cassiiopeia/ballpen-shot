import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 착지 손잡이 자리 계산 (뷰포트 좌표): 그림 층과 제스처 층이 같은 값을 씀
abstract final class LandingKnobGeometry {
  /// 착지점의 뷰포트 자리 (화면 밖이면 가장자리로 당긴 자리)
  static Offset toPointPosition(
    BallFlight flight,
    CanvasViewTransform viewTransform,
    Duration displayTime,
  ) {
    final int landingIndex = flight.landingIndex!;
    return viewTransform.toViewportPosition(
      viewTransform
          .toHandlePoints(
            flight.pointsInFrameAt(displayTime),
            landingIndex: landingIndex,
            edgeMarginPixels: BsSizes.handleHitRadius,
          )[landingIndex]
          .position,
    );
  }

  /// 착지점 > 손잡이 자리: 아래 > (아래가 좁으면) 화면 가운데 쪽 옆 > 위
  static Offset toCenter(Offset point, Size viewport) {
    const double edge = BsSizes.landingKnobDiameter / 2 + BsSpacing.sm;
    const double distance = BsSizes.landingKnobDistance;
    double clampX(double x) =>
        x.clamp(edge, math.max(edge, viewport.width - edge));
    final double bottomLimit = viewport.height - edge - BsSizes.touchTarget;
    if (point.dy + distance <= bottomLimit) {
      return Offset(clampX(point.dx), point.dy + distance);
    }
    final double sideX = point.dx > viewport.width / 2
        ? point.dx - distance
        : point.dx + distance;
    if (sideX >= edge && sideX <= viewport.width - edge) {
      return Offset(sideX, math.min(point.dy, bottomLimit));
    }
    return Offset(clampX(point.dx), point.dy - distance);
  }

  /// 누른 자리가 손잡이 안인지
  static bool isHit(
    BallFlight flight,
    CanvasViewTransform viewTransform,
    Duration displayTime,
    Offset viewportPosition,
  ) {
    final Offset center = toCenter(
      toPointPosition(flight, viewTransform, displayTime),
      viewTransform.viewportSize,
    );
    return (viewportPosition - center).distance <= BsSizes.landingKnobHitRadius;
  }
}
