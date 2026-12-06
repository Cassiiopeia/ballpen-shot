/// 원근 (모든 스타일 상시, 끄는 옵션 없음): 카메라 거리 > 굵기 배율, 멀어질수록 가늘게
/// 굵기 배율 = 1 / 거리 비율 (출발점 거리 = 1, 핀홀 투영에서 화면 크기는 거리에 반비례)
/// 거리 값이 있으면(물리 궤적 3D 투영) 그대로, 없으면 화면 경로 길이 비율로 거리 추정
abstract final class TrajectoryDepth {
  // 거리 추정: 끝 지점이 출발보다 몇 배 더 먼지 (1 + 이 값). 끝 굵기 배율 1 / 2.8 ≈ 0.36
  static const double _estimatedFarDistanceGain = 1.8;

  // 굵기 배율 하한 (먼 끝이 사라지지 않는 값), 상한 (다가오는 공도 정한 굵기보다 굵어지지 않음)
  static const double minimumWidthFactor = 0.3;
  static const double maximumWidthFactor = 1;

  /// 화면 경로 길이 비율(0..1) > 추정 거리 비율 (출발 1)
  /// 길이 비율 제곱: 출발 쪽 기울기 0 > 지면 페이드 구간에서 갑자기 얇아지지 않음
  static double estimateDistanceRatio(double lengthProgress) {
    final clampedProgress = lengthProgress.clamp(0.0, 1.0);
    return 1 + _estimatedFarDistanceGain * clampedProgress * clampedProgress;
  }

  /// 거리 비율(출발 1) > 굵기 배율 (하한·상한 적용)
  static double widthFactorForDistanceRatio(double distanceRatio) {
    if (!distanceRatio.isFinite || distanceRatio <= 0) {
      return maximumWidthFactor;
    }
    return (1 / distanceRatio).clamp(minimumWidthFactor, maximumWidthFactor);
  }

  /// 표본별 굵기 배율: 카메라 거리(표본 수와 같고 양수)가 있으면 출발 거리로 나눠 사용, 아니면 길이 비율로 추정
  /// cumulativeLengthsPixels: 표본별 출발점부터의 화면 경로 길이
  static List<double> widthFactorsForSamples({
    required List<double> cumulativeLengthsPixels,
    List<double>? cameraDistances,
  }) {
    final sampleCount = cumulativeLengthsPixels.length;
    if (_isUsableDistanceList(cameraDistances, sampleCount)) {
      final launchDistance = cameraDistances!.first;
      return List<double>.generate(
        sampleCount,
        (index) => widthFactorForDistanceRatio(
          cameraDistances[index] / launchDistance,
        ),
        growable: false,
      );
    }
    final totalLengthPixels = sampleCount == 0
        ? 0.0
        : cumulativeLengthsPixels.last;
    return List<double>.generate(sampleCount, (index) {
      final lengthProgress = totalLengthPixels <= 0
          ? 0.0
          : cumulativeLengthsPixels[index] / totalLengthPixels;
      return widthFactorForDistanceRatio(estimateDistanceRatio(lengthProgress));
    }, growable: false);
  }

  static bool _isUsableDistanceList(List<double>? distances, int sampleCount) =>
      distances != null &&
      sampleCount > 0 &&
      distances.length == sampleCount &&
      distances.every((distance) => distance.isFinite && distance > 0);
}
