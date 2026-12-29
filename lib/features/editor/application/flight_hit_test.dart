import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_polyline_distance.dart';

/// 터치 위치와 곡선 사이 거리 계산: 화면 좌표 꺾은선 기준 (확대 상태와 무관)
abstract final class FlightHitTest {
  /// 꺾은선 여럿 중 hitRadius 안에서 가장 가까운 번호, 없으면 null (같은 거리면 앞 번호)
  static int? findNearestPolylineIndex({
    required List<List<Offset>> polylines,
    required Offset position,
    required double hitRadius,
  }) {
    int? nearestIndex;
    double nearestDistance = double.infinity;
    for (final (int index, List<Offset> polyline) in polylines.indexed) {
      final double distance = TrajectoryPolylineDistance.toPoint(
        polyline,
        position,
      );
      if (distance <= hitRadius && distance < nearestDistance) {
        nearestDistance = distance;
        nearestIndex = index;
      }
    }
    return nearestIndex;
  }
}
