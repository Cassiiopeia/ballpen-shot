import 'dart:math' as math;

import 'ball_model_settings.dart';
import 'heatmap_plane.dart';

/// 모델 크롭 한 개 (축소 띠 px): 추론 상자(8의 배수), 띠 전체 추론과 값이 같은 안쪽 상자
class ModelCrop {
  const ModelCrop({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.innerLeft,
    required this.innerTop,
    required this.innerWidth,
    required this.innerHeight,
  });

  final int left;
  final int top;
  final int width;
  final int height;
  final int innerLeft;
  final int innerTop;
  final int innerWidth;
  final int innerHeight;
}

/// 거친 탐색 봉우리 > 가까운 것끼리 묶음 > 묶음마다 안쪽 상자 + 문맥 여백 크롭
/// 여백이 수용 영역보다 넓고 위치가 8의 배수라 안쪽 값이 띠 전체 추론과 같음 (띠 경계는 같은 0 채움)
abstract final class AddressCropPlanner {
  static List<ModelCrop> planCrops(
    List<HeatmapPeak> coarsePeaks, {
    required int bandWidth,
    required int bandHeight,
  }) {
    final List<HeatmapPeak> sorted = List<HeatmapPeak>.of(coarsePeaks)
      ..sort(
        (HeatmapPeak first, HeatmapPeak second) =>
            second.probability.compareTo(first.probability),
      );
    // 묶음: 중심(가장 강한 봉우리)과 외곽 (left, top, right, bottom)
    final List<(HeatmapPeak, List<double>)> clusters =
        <(HeatmapPeak, List<double>)>[];
    for (final HeatmapPeak peak in sorted) {
      final (HeatmapPeak, List<double>)? near = _nearestCluster(clusters, peak);
      if (near == null) {
        clusters.add((peak, <double>[peak.x, peak.y, peak.x, peak.y]));
        continue;
      }
      final List<double> bounds = near.$2;
      bounds[0] = math.min(bounds[0], peak.x);
      bounds[1] = math.min(bounds[1], peak.y);
      bounds[2] = math.max(bounds[2], peak.x);
      bounds[3] = math.max(bounds[3], peak.y);
    }
    return <ModelCrop>[
      for (final (HeatmapPeak, List<double>) cluster in clusters)
        _toCrop(
          cluster.$2,
          bandWidth,
          bandHeight,
          BallModelSettings.cropCoreHalfModelPixels,
        ),
    ];
  }

  /// 한 점(축소 띠 px) 중심 크롭: 안쪽 반 변 coreHalfModelPixels + 문맥 여백
  static ModelCrop planSpotCrop({
    required double x,
    required double y,
    required int coreHalfModelPixels,
    required int bandWidth,
    required int bandHeight,
  }) => _toCrop(
    <double>[x, y, x, y],
    bandWidth,
    bandHeight,
    coreHalfModelPixels,
  );

  static (HeatmapPeak, List<double>)? _nearestCluster(
    List<(HeatmapPeak, List<double>)> clusters,
    HeatmapPeak peak,
  ) {
    for (final (HeatmapPeak, List<double>) cluster in clusters) {
      final double distance = math.sqrt(
        math.pow(cluster.$1.x - peak.x, 2) + math.pow(cluster.$1.y - peak.y, 2),
      );
      if (distance <= BallModelSettings.cropMergeModelPixels) return cluster;
    }
    return null;
  }

  /// 외곽 > 안쪽(외곽 + 반 변) > 추론 상자(안쪽 + 여백, 8의 배수로 넓힘, 띠 안)
  static ModelCrop _toCrop(
    List<double> bounds,
    int bandWidth,
    int bandHeight,
    int core,
  ) {
    const int halo = BallModelSettings.cropHaloModelPixels;
    const int unit = BallModelSettings.modelStridePixels;
    final int innerLeft = math.max(0, bounds[0].floor() - core);
    final int innerTop = math.max(0, bounds[1].floor() - core);
    final int innerRight = math.min(bandWidth, bounds[2].ceil() + core + 1);
    final int innerBottom = math.min(bandHeight, bounds[3].ceil() + core + 1);
    final int left = math.max(0, (innerLeft - halo) ~/ unit * unit);
    final int top = math.max(0, (innerTop - halo) ~/ unit * unit);
    final int right = math.min(
      bandWidth,
      ((innerRight + halo + unit - 1) ~/ unit) * unit,
    );
    final int bottom = math.min(
      bandHeight,
      ((innerBottom + halo + unit - 1) ~/ unit) * unit,
    );
    return ModelCrop(
      left: left,
      top: top,
      width: right - left,
      height: bottom - top,
      innerLeft: innerLeft,
      innerTop: innerTop,
      innerWidth: innerRight - innerLeft,
      innerHeight: innerBottom - innerTop,
    );
  }
}
