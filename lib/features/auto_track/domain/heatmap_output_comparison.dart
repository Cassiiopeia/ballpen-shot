import 'dart:math' as math;
import 'dart:typed_data';

import 'heatmap_window_peaks.dart';

/// 두 히트맵 비교 결과: 앱이 읽는 것(봉우리 위치·확률)이 같은지와 가장 어긋난 값
typedef HeatmapComparison = ({
  bool isSame,
  int peakCount,
  double worstPositionPixels,
  double worstConfidenceDifference,
  double worstRawDifference,
});

/// 가속 장치 출력 비교: 앱이 히트맵을 읽는 방식 그대로 봉우리(7x7 국소 최대, 확률 >= 문턱)가 같은지 봄
/// 한계 근거: 히트맵 한 칸 = 원본 영상 1px, 봉우리 최소 확률 HeatmapWindowPeaks.peakFloor 0.03,
/// 연결 문 기본 반경 10px (FlightDotSettings.gateBasePixels), 후보 봉우리 평균 문턱 0.4 (BallModelSettings)
abstract final class HeatmapOutputComparison {
  // 확인 대상 봉우리 최소 확률: 봉우리 최소 확률 0.03 + 확률 차 한계 0.02 (이보다 높으면 차이만으로 문턱 아래로 못 내려감)
  static const double decisivePeakProbability = 0.05;
  // 같은 봉우리로 보는 거리 (영상 px): 이웃 칸(대각선 1.41px)까지, 연결 문 10px 의 1/6 이하
  static const double maximumPositionPixels = 1.5;
  // 같은 봉우리의 확률 차 한계: 0.03 문턱 위 여유와 같아 문턱을 넘나들지 않음
  static const double maximumConfidenceDifference = 0.02;
  // 깨진 출력만 거르는 거친 한계 (원본 값 차): NaN·빈 출력·밀린 출력은 이보다 훨씬 큼
  static const double brokenOutputRawDifference = 0.25;

  /// 입력 한 장(한 변 side 정사각)의 두 출력 비교: 깨짐 검사 > 봉우리 양방향 짝짓기 (CPU 봉우리가 없으면 증명 불가라 같지 않음)
  static HeatmapComparison compare(Float32List expected, Float32List actual) {
    const HeatmapComparison different = (
      isSame: false,
      peakCount: 0,
      worstPositionPixels: double.infinity,
      worstConfidenceDifference: double.infinity,
      worstRawDifference: double.infinity,
    );
    final int side = math.sqrt(expected.length).round();
    if (expected.isEmpty ||
        expected.length != actual.length ||
        side * side != expected.length) {
      return different;
    }
    double rawDifference = 0;
    for (int pixel = 0; pixel < expected.length; pixel++) {
      final double difference = (expected[pixel] - actual[pixel]).abs();
      // NaN 은 비교가 거짓이라 깨진 출력으로 처리
      if (!(difference <= rawDifference)) {
        if (difference.isNaN) return different;
        rawDifference = difference;
      }
    }
    final List<_Peak> expectedPeaks = _findPeaks(expected, side);
    final List<_Peak> actualPeaks = _findPeaks(actual, side);
    double worstPosition = 0;
    double worstConfidence = 0;
    bool isSame =
        rawDifference <= brokenOutputRawDifference && expectedPeaks.isNotEmpty;
    for (final (List<_Peak> from, List<_Peak> to)
        in <(List<_Peak>, List<_Peak>)>[
          (expectedPeaks, actualPeaks),
          (actualPeaks, expectedPeaks),
        ]) {
      for (final _Peak peak in from) {
        final _Peak? match = _nearest(peak, to);
        if (match == null) {
          isSame = false;
          worstPosition = double.infinity;
          continue;
        }
        worstPosition = math.max(worstPosition, peak.distanceTo(match));
        worstConfidence = math.max(
          worstConfidence,
          (peak.probability - match.probability).abs(),
        );
      }
    }
    return (
      isSame:
          isSame &&
          worstPosition <= maximumPositionPixels &&
          worstConfidence <= maximumConfidenceDifference,
      peakCount: expectedPeaks.length,
      worstPositionPixels: worstPosition,
      worstConfidenceDifference: worstConfidence,
      worstRawDifference: rawDifference,
    );
  }

  static _Peak? _nearest(_Peak peak, List<_Peak> candidates) {
    _Peak? nearest;
    double nearestDistance = maximumPositionPixels;
    for (final _Peak candidate in candidates) {
      final double distance = peak.distanceTo(candidate);
      if (distance <= nearestDistance) {
        nearest = candidate;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// 7x7 창 국소 최대이면서 확인 대상 확률 이상인 칸 (앱의 봉우리 판정과 같은 창 반경)
  static List<_Peak> _findPeaks(Float32List values, int side) {
    final int radius = HeatmapWindowPeaks.peakRadius;
    final List<_Peak> peaks = <_Peak>[];
    for (int y = 0; y < side; y++) {
      for (int x = 0; x < side; x++) {
        final double probability = values[y * side + x];
        if (!(probability >= decisivePeakProbability)) continue;
        bool isLocalMaximum = true;
        for (
          int near = math.max(0, y - radius);
          near <= math.min(side - 1, y + radius) && isLocalMaximum;
          near++
        ) {
          for (
            int across = math.max(0, x - radius);
            across <= math.min(side - 1, x + radius);
            across++
          ) {
            if (values[near * side + across] > probability) {
              isLocalMaximum = false;
              break;
            }
          }
        }
        if (isLocalMaximum) peaks.add(_Peak(x, y, probability));
      }
    }
    return peaks;
  }
}

class _Peak {
  const _Peak(this.x, this.y, this.probability);

  final int x;
  final int y;
  final double probability;

  double distanceTo(_Peak other) =>
      math.sqrt(math.pow(x - other.x, 2) + math.pow(y - other.y, 2));
}
