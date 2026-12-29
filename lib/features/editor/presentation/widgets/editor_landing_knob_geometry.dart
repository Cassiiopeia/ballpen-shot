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

  /// 지금 화면의 손잡이 중심: 착지점 자리 + 피할 선(공 포함)
  static Offset toKnobCenter(
    BallFlight flight,
    CanvasViewTransform viewTransform,
    Duration displayTime,
  ) {
    final List<Offset> samples = flight.cameraMotion == null
        ? flight.curve.samples
        : flight.curveSamplesInFrameAt(displayTime);
    return toCenter(
      toPointPosition(flight, viewTransform, displayTime),
      viewTransform.viewportSize,
      linePositions: samples.map(viewTransform.toViewportPosition).toList(),
    );
  }

  /// 착지점 > 손잡이 자리: 아래 > (아래가 좁으면) 선·공에서 먼 옆 > 양옆 다 가까우면 위
  static Offset toCenter(
    Offset point,
    Size viewport, {
    required List<Offset> linePositions,
  }) {
    const double edge = BsSizes.landingKnobDiameter / 2 + BsSpacing.sm;
    const double distance = BsSizes.landingKnobDistance;
    double clampX(double x) =>
        x.clamp(edge, math.max(edge, viewport.width - edge));
    final double bottomLimit = viewport.height - edge - BsSizes.touchTarget;
    if (point.dy + distance <= bottomLimit) {
      return Offset(clampX(point.dx), point.dy + distance);
    }
    final double sideY = math.min(point.dy, bottomLimit);
    double clearance(Offset center) => linePositions.fold(
      double.infinity,
      (double nearest, Offset position) =>
          math.min(nearest, (position - center).distance),
    );
    Offset? best;
    for (final double wantedX in <double>[
      point.dx - distance,
      point.dx + distance,
    ]) {
      // 화면 끝이면 안쪽으로 당김, 당겨도 착지점을 덮지 않을 때만
      final Offset side = Offset(clampX(wantedX), sideY);
      if ((side.dx - point.dx).abs() < edge) continue;
      if (clearance(side) < edge) continue;
      if (best == null || clearance(side) > clearance(best)) best = side;
    }
    return best ?? Offset(clampX(point.dx), point.dy - distance);
  }

  /// 누른 자리가 손잡이 안인지
  static bool isHit(
    BallFlight flight,
    CanvasViewTransform viewTransform,
    Duration displayTime,
    Offset viewportPosition,
  ) =>
      (viewportPosition - toKnobCenter(flight, viewTransform, displayTime))
          .distance <=
      BsSizes.landingKnobHitRadius;
}
