import 'dart:math' as math;
import 'dart:ui';

/// 꺾은선(점 1개 이상)에서 position 까지 가장 가까운 거리
double toPolylineDistance(List<Offset> line, Offset position) {
  double nearest = (line.first - position).distance;
  for (int index = 1; index < line.length; index++) {
    final Offset step = line[index] - line[index - 1];
    final Offset offset = position - line[index - 1];
    final double ratio = step.distanceSquared == 0
        ? 0
        : ((offset.dx * step.dx + offset.dy * step.dy) / step.distanceSquared)
              .clamp(0.0, 1.0);
    nearest = math.min(nearest, (offset - step * ratio).distance);
  }
  return nearest;
}
