import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';

/// 터치 위치와 곡선 사이 거리 계산: 화면 좌표 꺾은선 기준 (확대 상태와 무관)
abstract final class FlightHitTest {
  /// 위치에서 꺾은선까지 최단 거리 (표본 1개면 그 점까지, 비었으면 무한대)
  static double distanceToPolyline(List<Offset> polyline, Offset position) {
    if (polyline.isEmpty) return double.infinity;
    if (polyline.length == 1) return (position - polyline.first).distance;
    double nearestDistance = double.infinity;
    for (int index = 1; index < polyline.length; index++) {
      final double distance = PointHandleGeometry.distanceToSegment(
        position,
        polyline[index - 1],
        polyline[index],
      );
      if (distance < nearestDistance) nearestDistance = distance;
    }
    return nearestDistance;
  }

  /// 꺾은선 여럿 중 hitRadius 안에서 가장 가까운 번호, 없으면 null (같은 거리면 앞 번호)
  static int? findNearestPolylineIndex({
    required List<List<Offset>> polylines,
    required Offset position,
    required double hitRadius,
  }) {
    int? nearestIndex;
    double nearestDistance = double.infinity;
    for (final (int index, List<Offset> polyline) in polylines.indexed) {
      final double distance = distanceToPolyline(polyline, position);
      if (distance <= hitRadius && distance < nearestDistance) {
        nearestDistance = distance;
        nearestIndex = index;
      }
    }
    return nearestIndex;
  }
}
