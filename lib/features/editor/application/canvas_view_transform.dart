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

  /// 터치 위치에서 화면 기준 hitRadius 안의 가장 가까운 점 번호, 없으면 null
  int? findNearestPointIndex({
    required List<TrajectoryPoint> points,
    required Offset viewportPosition,
    required double hitRadius,
    bool Function(int pointIndex)? hasHandle,
  }) {
    return PointHandleGeometry.findNearestPointIndex(
      points: points,
      hasHandle: hasHandle,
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
