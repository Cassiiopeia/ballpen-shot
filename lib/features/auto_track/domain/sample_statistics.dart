import 'dart:typed_data';

/// 밝기 표본 통계: 백분위(선형 보간), 중앙값
abstract final class SampleStatistics {
  /// 표본(앞에서 count개) > 백분위 값. 표본을 제자리 정렬함
  static double percentileInPlace(
    Float64List samples,
    int count,
    double share,
  ) {
    final Float64List sorted = Float64List.sublistView(samples, 0, count)
      ..sort();
    final double position = (count - 1) * share;
    final int lower = position.floor();
    final int upper = lower + 1 < count ? lower + 1 : lower;
    return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
  }
}
