import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_polyline_distance.dart';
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

  /// 좁은 영상이면 작은 손잡이
  static bool isSmall(Size viewport) =>
      viewport.width < BsSizes.landingKnobSmallViewportWidth;

  static double toDiameter(Size viewport) => isSmall(viewport)
      ? BsSizes.landingKnobSmallDiameter
      : BsSizes.landingKnobDiameter;

  static double toHitRadius(Size viewport) => isSmall(viewport)
      ? BsSizes.landingKnobSmallHitRadius
      : BsSizes.landingKnobHitRadius;

  /// 착지점 > 손잡이 자리. 넓은 영상: 아래 > 선·공에서 먼 옆 > 위
  /// 좁은 영상: 옆·아래·위 가운데 선·공에서 가장 먼 자리
  static Offset toCenter(
    Offset point,
    Size viewport, {
    required List<Offset> linePositions,
  }) {
    final double edge = toDiameter(viewport) / 2 + BsSpacing.sm;
    final double distance = isSmall(viewport)
        ? BsSizes.landingKnobSmallDistance
        : BsSizes.landingKnobDistance;
    double clampX(double x) =>
        x.clamp(edge, math.max(edge, viewport.width - edge));
    final double bottomLimit = viewport.height - edge - BsSizes.touchTarget;
    final Offset below = Offset(clampX(point.dx), point.dy + distance);
    final Offset above = Offset(clampX(point.dx), point.dy - distance);
    final bool canSitBelow = below.dy <= bottomLimit;
    if (canSitBelow && !isSmall(viewport)) return below;
    double clearance(Offset center) =>
        TrajectoryPolylineDistance.toPoint(linePositions, center);
    // 화면 끝이면 안쪽으로 당김, 당겨도 착지점을 덮지 않을 때만
    final double sideY = math.min(point.dy, bottomLimit);
    final List<Offset> candidates = <Offset>[
      for (final double x in <double>[point.dx - distance, point.dx + distance])
        if ((clampX(x) - point.dx).abs() >= edge) Offset(clampX(x), sideY),
      if (isSmall(viewport) && canSitBelow) below,
    ];
    Offset? best;
    for (final Offset candidate in candidates) {
      if (clearance(candidate) < edge) continue;
      if (best == null || clearance(candidate) > clearance(best)) {
        best = candidate;
      }
    }
    return best ?? above;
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
      toHitRadius(viewTransform.viewportSize);
}
