import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 점 손잡이 좌표 계산: 화면 좌표 <-> 정규화 좌표, 터치 위치의 손잡이 찾기
abstract final class PointHandleGeometry {
  /// 캔버스 안 위치 > 정규화 좌표 (0..1)
  static Offset toNormalizedPosition(Offset canvasPosition, Size canvasSize) {
    if (canvasSize.isEmpty) return Offset.zero;
    return Offset(
      clampDouble(canvasPosition.dx / canvasSize.width, 0, 1),
      clampDouble(canvasPosition.dy / canvasSize.height, 0, 1),
    );
  }

  /// 정규화 좌표 > 캔버스 안 위치
  static Offset toCanvasPosition(Offset normalizedPosition, Size canvasSize) {
    return Offset(
      normalizedPosition.dx * canvasSize.width,
      normalizedPosition.dy * canvasSize.height,
    );
  }

  /// 터치 위치에서 hitRadius 안의 가장 가까운 점 번호, 없으면 null
  static int? findNearestPointIndex({
    required List<TrajectoryPoint> points,
    required Offset canvasPosition,
    required Size canvasSize,
    required double hitRadius,
  }) {
    int? nearestPointIndex;
    double nearestDistance = hitRadius;
    for (int pointIndex = 0; pointIndex < points.length; pointIndex++) {
      final double distance =
          (toCanvasPosition(points[pointIndex].position, canvasSize) -
                  canvasPosition)
              .distance;
      if (distance <= nearestDistance) {
        nearestDistance = distance;
        nearestPointIndex = pointIndex;
      }
    }
    return nearestPointIndex;
  }
}
