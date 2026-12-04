import 'dart:typed_data';

/// 공 히트맵 한 장: 모델 출력 확률(0..1, 행 우선)
class HeatmapPlane {
  const HeatmapPlane({
    required this.width,
    required this.height,
    required this.values,
  });

  final int width;
  final int height;
  final Float32List values;

  double valueAt(int column, int row) => values[row * width + column];
}

/// 히트맵 봉우리: 위치(히트맵 px)와 확률
class HeatmapPeak {
  const HeatmapPeak({
    required this.x,
    required this.y,
    required this.probability,
  });

  final double x;
  final double y;
  final double probability;
}
