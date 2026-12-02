import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 높이 기준 2색 경로 나누기: 보이는 구간 > 전환 지점 앞 Path, 뒤 Path (없는 쪽은 null)
/// 전환 지점은 양쪽 Path가 공유해 이음매 없이 이어짐
class TrajectoryPeakColorPaths {
  const TrajectoryPeakColorPaths._(this.beforePath, this.afterPath);

  final Path? beforePath;
  final Path? afterPath;

  factory TrajectoryPeakColorPaths.split(TrajectoryVisiblePath visiblePath) {
    final splitSampleIndex = visiblePath.peakColorSplitSampleIndex;
    final beforePoints = <Offset>[];
    final afterPoints = <Offset>[];
    for (var index = 0; index < visiblePath.points.length; index++) {
      (visiblePath.sampleIndexes[index] < splitSampleIndex
              ? beforePoints
              : afterPoints)
          .add(visiblePath.points[index]);
    }
    // 양쪽에 걸친 구간은 전환 지점을 공유 (한쪽뿐이면 전환 지점으로 연장하지 않음)
    if (beforePoints.isNotEmpty && afterPoints.isNotEmpty) {
      final splitPoint = visiblePath.pointAtSampleIndex(splitSampleIndex);
      beforePoints.add(splitPoint);
      afterPoints.insert(0, splitPoint);
    }
    return TrajectoryPeakColorPaths._(
      _toPath(beforePoints),
      _toPath(afterPoints),
    );
  }

  static Path? _toPath(List<Offset> points) {
    if (points.isEmpty) return null;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }
}
