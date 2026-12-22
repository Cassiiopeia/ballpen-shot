import 'dart:math' as math;
import 'dart:typed_data';

import 'heatmap_plane.dart';

/// 화소 범위 [left, right) x [top, bottom)
typedef PixelSpan = ({int left, int top, int right, int bottom});

/// 히트맵 조각의 창 봉우리: 7x7 창 최댓값, 바닥 확률 이상
abstract final class HeatmapWindowPeaks {
  // 봉우리 판정 7x7 창 반경 (px)
  static const int peakRadius = 3;
  // 봉우리 최소 확률 (float32 비교, 원본 flight_infer.PEAK_FLOOR 0.03)
  static final double peakFloor = Float32List.fromList(<double>[0.03])[0];

  /// 상자 안 봉우리 (바닥 이상이고 7x7 창에 더 큰 값 없음) > 확률 내림차순, 동률은 행 우선
  static List<HeatmapPeak> collectPeaks(
    Float32List part,
    PixelSpan partSpan,
    PixelSpan box,
  ) {
    final int partWidth = partSpan.right - partSpan.left;
    final int partHeight = partSpan.bottom - partSpan.top;
    final List<HeatmapPeak> peaks = <HeatmapPeak>[];
    for (int y = box.top; y < box.bottom; y++) {
      for (int x = box.left; x < box.right; x++) {
        final int column = x - partSpan.left, row = y - partSpan.top;
        final double probability = part[row * partWidth + column];
        // 대부분의 화소는 바닥 미만: 창 비교를 하지 않음 (#675)
        if (probability >= peakFloor &&
            _isWindowMaximum(
              part,
              partWidth,
              partHeight,
              column: column,
              row: row,
              probability: probability,
            )) {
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

  /// 7x7 창(조각 밖은 제외)에 더 큰 값이 없는지
  static bool _isWindowMaximum(
    Float32List part,
    int partWidth,
    int partHeight, {
    required int column,
    required int row,
    required double probability,
  }) {
    final int left = math.max(0, column - peakRadius);
    final int right = math.min(partWidth - 1, column + peakRadius);
    final int bottom = math.min(partHeight - 1, row + peakRadius);
    for (int near = math.max(0, row - peakRadius); near <= bottom; near++) {
      for (
        int index = near * partWidth + left;
        index <= near * partWidth + right;
        index++
      ) {
        if (part[index] > probability) return false;
      }
    }
    return true;
  }
}
