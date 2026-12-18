import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/flight_hit_test.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 캔버스 보기 변환: 뷰포트(화면) 위치 <-> 정규화 좌표, 화면 기준 손잡이·타구 선 판정
/// 적용 순서: 정규화 > 캔버스 > 좌우 반전 > 확대·이동 > 뷰포트
@immutable
class CanvasViewTransform {
  const CanvasViewTransform({
    required this.viewportSize,
    required this.zoom,
    required this.isMirrored,
  });

  // 확대 전 캔버스 크기와 같음
  final Size viewportSize;
  final CanvasZoom zoom;
  final bool isMirrored;

  /// 뷰포트 위치 > 정규화 좌표 (0..1)
  Offset toNormalizedPosition(Offset viewportPosition) {
    return PointHandleGeometry.toNormalizedPosition(
      _flipIfMirrored(zoom.toCanvasPosition(viewportPosition)),
      viewportSize,
    );
  }

  /// 정규화 좌표 > 뷰포트 위치
  Offset toViewportPosition(Offset normalizedPosition) {
    return zoom.toViewportPosition(
      _flipIfMirrored(
        PointHandleGeometry.toCanvasPosition(normalizedPosition, viewportSize),
      ),
    );
  }

  /// 손잡이 자리 점 목록: 착지 점만 보이는 영역 안으로 당김 (영상 밖 착지도 잡을 수 있게, #312)
  /// edgeMarginPixels: 뷰포트 가장자리에서 띄울 화면 거리
  List<TrajectoryPoint> toHandlePoints(
    List<TrajectoryPoint> points, {
    required int? landingIndex,
    required double edgeMarginPixels,
  }) {
    if (landingIndex == null || landingIndex >= points.length) return points;
    final TrajectoryPoint landing = points[landingIndex];
    final Offset visiblePosition = _toVisiblePosition(
      landing.position,
      edgeMarginPixels: edgeMarginPixels,
    );
    if (visiblePosition == landing.position) return points;
    return <TrajectoryPoint>[
      ...points.take(landingIndex),
      TrajectoryPoint(time: landing.time, position: visiblePosition),
      ...points.skip(landingIndex + 1),
    ];
  }

  /// 정규화 좌표 > 뷰포트 안쪽으로 당긴 정규화 좌표 (영역이 너무 작으면 그대로)
  Offset _toVisiblePosition(
    Offset normalizedPosition, {
    required double edgeMarginPixels,
  }) {
    final Offset viewportPosition = toViewportPosition(normalizedPosition);
    final double rightLimit = viewportSize.width - edgeMarginPixels;
    final double bottomLimit = viewportSize.height - edgeMarginPixels;
    if (rightLimit < edgeMarginPixels || bottomLimit < edgeMarginPixels) {
      return normalizedPosition;
    }
    final Offset visiblePosition = Offset(
      clampDouble(viewportPosition.dx, edgeMarginPixels, rightLimit),
      clampDouble(viewportPosition.dy, edgeMarginPixels, bottomLimit),
    );
    return visiblePosition == viewportPosition
        ? normalizedPosition
        : toNormalizedPosition(visiblePosition);
  }

  /// 영상 가장자리에 중심이 걸친 손잡이까지 표시
  bool isInViewport(Offset position) {
    final Offset center = toViewportPosition(position);
    return center.dx >= 0 &&
        center.dx <= viewportSize.width &&
        center.dy >= 0 &&
        center.dy <= viewportSize.height;
  }

  /// 터치 위치에서 화면 기준 hitRadius 안의 가장 가까운 점 번호, 없으면 null
  int? findNearestPointIndex({
    required List<TrajectoryPoint> points,
    required Offset viewportPosition,
    required double hitRadius,
    bool Function(int pointIndex)? hasHandle,
  }) {
    return PointHandleGeometry.findNearestPointIndex(
      points: points,
      // 확대 후 원본 프레임 안에 남아도 뷰포트 밖으로 밀린 점은 선택에서 제외
      hasHandle: (int index) =>
          (hasHandle?.call(index) ?? true) &&
          isInViewport(points[index].position),
      canvasPosition: _flipIfMirrored(zoom.toCanvasPosition(viewportPosition)),
      canvasSize: viewportSize,
      // 캔버스 거리 = 화면 거리 / 배율
      hitRadius: hitRadius / zoom.scale,
    );
  }

  /// 터치 위치에서 화면 기준 hitRadius 안의 가장 가까운 타구 번호, 없으면 null (점 없는 타구는 건너뜀)
  /// 곡선은 displayTime 프레임의 화면 좌표로 옮겨 비교 (카메라 움직임)
  int? findNearestFlightIndex({
    required List<BallFlight> flights,
    required Offset viewportPosition,
    required double hitRadius,
    required Duration displayTime,
  }) {
    return FlightHitTest.findNearestPolylineIndex(
      polylines: <List<Offset>>[
        for (final BallFlight flight in flights)
          <Offset>[
            for (final Offset sample in flight.curveSamplesInFrameAt(
              displayTime,
            ))
              toViewportPosition(sample),
          ],
      ],
      position: viewportPosition,
      hitRadius: hitRadius,
    );
  }

  Offset _flipIfMirrored(Offset canvasPosition) {
    if (!isMirrored) return canvasPosition;
    return Offset(viewportSize.width - canvasPosition.dx, canvasPosition.dy);
  }
}
