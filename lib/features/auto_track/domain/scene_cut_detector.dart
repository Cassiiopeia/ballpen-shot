import 'gray_frame.dart';

/// 장면 컷 찾기: 연속 프레임의 밝기 분포가 크게 바뀌는 첫 위치 (편집 영상: 컷 뒤는 다른 장면)
/// 카메라 흔들림·이동은 분포가 거의 그대로라 컷으로 보지 않음
abstract final class SceneCutDetector {
  // 밝기 분포 칸 수
  static const int histogramBinCount = 32;
  // 컷으로 보는 분포 차이 (0..1). 실영상: 편집 컷 0.51 이상, 한 장면 영상 79편 최대 0.11
  static const double minimumCutDistance = 0.3;
  // 분포를 세는 화소 간격
  static const int pixelStride = 3;

  /// fromIndex 뒤에서 새 장면이 시작하는 첫 프레임 위치 (없으면 null)
  static int? findFirstCut(List<GrayFrame> frames, {required int fromIndex}) {
    if (fromIndex < 0 || fromIndex >= frames.length) return null;
    List<double> previous = _buildHistogram(frames[fromIndex]);
    for (int index = fromIndex + 1; index < frames.length; index++) {
      final List<double> current = _buildHistogram(frames[index]);
      if (_measureDistance(previous, current) >= minimumCutDistance) {
        return index;
      }
      previous = current;
    }
    return null;
  }

  /// 화소 밝기 > 칸별 비율
  static List<double> _buildHistogram(GrayFrame frame) {
    final List<int> counts = List<int>.filled(histogramBinCount, 0);
    int sampleCount = 0;
    for (int index = 0; index < frame.pixels.length; index += pixelStride) {
      counts[frame.pixels[index] * histogramBinCount ~/ 256]++;
      sampleCount++;
    }
    return <double>[for (final int count in counts) count / sampleCount];
  }

  /// 두 분포가 겹치지 않는 비율 (0 같음, 1 전혀 다름)
  static double _measureDistance(List<double> first, List<double> second) {
    double total = 0;
    for (int bin = 0; bin < histogramBinCount; bin++) {
      total += (first[bin] - second[bin]).abs();
    }
    return total / 2;
  }
}
