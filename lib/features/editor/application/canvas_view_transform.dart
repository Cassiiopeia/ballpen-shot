import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 캔버스 보기 변환: 뷰포트(화면) 위치 <-> 정규화 좌표, 화면 기준 손잡이·곡선 판정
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

  /// 터치 위치에서 화면 기준 hitRadius 안의 가장 가까운 점 번호, 없으면 null
  int? findNearestPointIndex({
    required List<TrajectoryPoint> points,
    required Offset viewportPosition,
    required double hitRadius,
  }) {
    return PointHandleGeometry.findNearestPointIndex(
      points: points,
      canvasPosition: _flipIfMirrored(zoom.toCanvasPosition(viewportPosition)),
      canvasSize: viewportSize,
      // 캔버스 거리 = 화면 거리 / 배율
      hitRadius: hitRadius / zoom.scale,
    );
  }

  /// 터치 위치가 화면 기준 hitRadius 안에서 점이나 곡선에 닿는지 (숨은 손잡이 꺼내기 판정)
  bool isNearTrajectory({
    required List<TrajectoryPoint> points,
    required List<Offset> curveSamples,
    required Offset viewportPosition,
    required double hitRadius,
  }) {
    final bool isNearPoint =
        findNearestPointIndex(
          points: points,
          viewportPosition: viewportPosition,
          hitRadius: hitRadius,
        ) !=
        null;
    if (isNearPoint) return true;
    for (int index = 1; index < curveSamples.length; index++) {
      final double distance = PointHandleGeometry.distanceToSegment(
        viewportPosition,
        toViewportPosition(curveSamples[index - 1]),
        toViewportPosition(curveSamples[index]),
      );
      if (distance <= hitRadius) return true;
    }
    return false;
  }

  Offset _flipIfMirrored(Offset canvasPosition) {
    if (!isMirrored) return canvasPosition;
    return Offset(viewportSize.width - canvasPosition.dx, canvasPosition.dy);
  }
}
