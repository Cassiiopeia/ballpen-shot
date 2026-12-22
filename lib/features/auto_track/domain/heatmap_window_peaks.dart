import 'dart:math' as math;
import 'dart:typed_data';

import 'heatmap_plane.dart';

/// 화소 범위 [left, right) x [top, bottom)
typedef PixelSpan = ({int left, int top, int right, int bottom});

/// 히트맵 조각의 창 봉우리: 7x7 국소 최대, 바닥 확률 이상
abstract final class HeatmapWindowPeaks {
  // 봉우리 판정 7x7 창 반경 (px)
  static const int peakRadius = 3;
  // 봉우리 최소 확률 (float32 비교, 원본 flight_infer.PEAK_FLOOR 0.03)
  static final double peakFloor = Float32List.fromList(<double>[0.03])[0];

  /// 7x7 국소 최대 (가로 > 세로 분리, 범위 밖은 제외)
  static Float32List computeLocalMaximums(
    Float32List part,
    int partWidth,
    int partHeight,
  ) {
    final Float32List horizontal = Float32List(part.length);
    for (int y = 0; y < partHeight; y++) {
      for (int x = 0; x < partWidth; x++) {
        double maximum = part[y * partWidth + x];
        for (
          int near = math.max(0, x - peakRadius);
          near <= math.min(partWidth - 1, x + peakRadius);
          near++
        ) {
          final double value = part[y * partWidth + near];
          if (value > maximum) maximum = value;
        }
        horizontal[y * partWidth + x] = maximum;
      }
    }
    final Float32List both = Float32List(part.length);
    for (int y = 0; y < partHeight; y++) {
      for (int x = 0; x < partWidth; x++) {
        double maximum = horizontal[y * partWidth + x];
        for (
          int near = math.max(0, y - peakRadius);
          near <= math.min(partHeight - 1, y + peakRadius);
          near++
        ) {
          final double value = horizontal[near * partWidth + x];
          if (value > maximum) maximum = value;
        }
        both[y * partWidth + x] = maximum;
      }
    }
    return both;
  }

  /// 상자 안 봉우리 (국소 최대와 같고 바닥 이상) > 확률 내림차순, 동률은 행 우선
  static List<HeatmapPeak> collectPeaks(
    Float32List part,
    Float32List localMaximums,
    PixelSpan partSpan,
    PixelSpan box,
  ) {
    final int partWidth = partSpan.right - partSpan.left;
    final List<HeatmapPeak> peaks = <HeatmapPeak>[];
    for (int y = box.top; y < box.bottom; y++) {
      for (int x = box.left; x < box.right; x++) {
        final int index = (y - partSpan.top) * partWidth + x - partSpan.left;
        final double probability = part[index];
        if (probability >= peakFloor && probability == localMaximums[index]) {
          peaks.add(
            HeatmapPeak(
              x: x.toDouble(),
              y: y.toDouble(),
              probability: probability,
            ),
          );
        }
      }
    }
    peaks.sort((HeatmapPeak first, HeatmapPeak second) {
      final int byProbability = second.probability.compareTo(first.probability);
      if (byProbability != 0) return byProbability;
      final int byRow = first.y.compareTo(second.y);
      return byRow != 0 ? byRow : first.x.compareTo(second.x);
    });
    return peaks;
  }
}
