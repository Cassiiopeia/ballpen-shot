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

  /// 정규화 좌표가 영상 화면 안인지 (자동 초안의 화면 밖 점은 손잡이 없음)
  static bool isInsideFrame(Offset normalizedPosition) =>
      normalizedPosition.dx >= 0 &&
      normalizedPosition.dx <= 1 &&
      normalizedPosition.dy >= 0 &&
      normalizedPosition.dy <= 1;

  /// 터치 위치에서 hitRadius 안의 가장 가까운 화면 안 점 번호, 없으면 null
  /// hasHandle: 손잡이가 있는 점만 (없으면 전부, 외삽 꼬리 점 제외용)
  static int? findNearestPointIndex({
    required List<TrajectoryPoint> points,
    required Offset canvasPosition,
    required Size canvasSize,
    required double hitRadius,
    bool Function(int pointIndex)? hasHandle,
  }) {
    int? nearestPointIndex;
    double nearestDistance = hitRadius;
    for (int pointIndex = 0; pointIndex < points.length; pointIndex++) {
      if (!isInsideFrame(points[pointIndex].position) ||
          !(hasHandle?.call(pointIndex) ?? true)) {
        continue;
      }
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

  /// 점에서 선분(start-end)까지 최단 거리
  static double distanceToSegment(Offset point, Offset start, Offset end) {
    final Offset segment = end - start;
    final double segmentLengthSquared = segment.distanceSquared;
    if (segmentLengthSquared == 0) return (point - start).distance;
    // 선분 위 가장 가까운 위치의 비율 (0 시작점, 1 끝점)
    final Offset fromStart = point - start;
    final double projection = clampDouble(
      (fromStart.dx * segment.dx + fromStart.dy * segment.dy) /
          segmentLengthSquared,
      0,
      1,
    );
    return (point - (start + segment * projection)).distance;
  }
}
