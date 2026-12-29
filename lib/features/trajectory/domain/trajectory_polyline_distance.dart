import 'dart:ui';

/// 점과 선분·꺾은선 사이 거리 (터치 판정과 손잡이 숨김이 같은 계산)
abstract final class TrajectoryPolylineDistance {
  /// 점에서 선분(start-end)까지 최단 거리
  static double toSegment(Offset point, Offset start, Offset end) {
    final Offset segment = end - start;
    final double segmentLengthSquared = segment.distanceSquared;
    if (segmentLengthSquared == 0) return (point - start).distance;
    // 선분 위 가장 가까운 위치의 비율 (0 시작점, 1 끝점)
    final Offset fromStart = point - start;
    final double projection =
        ((fromStart.dx * segment.dx + fromStart.dy * segment.dy) /
                segmentLengthSquared)
            .clamp(0.0, 1.0);
    return (point - (start + segment * projection)).distance;
  }

  /// 점에서 꺾은선까지 최단 거리 (표본 1개면 그 점까지, 비었으면 무한대)
  static double toPoint(List<Offset> polyline, Offset point) {
    if (polyline.isEmpty) return double.infinity;
    if (polyline.length == 1) return (point - polyline.first).distance;
    double nearestDistance = double.infinity;
    for (int index = 1; index < polyline.length; index++) {
      final double distance = toSegment(
        point,
        polyline[index - 1],
        polyline[index],
      );
      if (distance < nearestDistance) nearestDistance = distance;
    }
    return nearestDistance;
  }
}
