import 'ball_model_settings.dart';

/// 비행 연쇄 요약 (원본 m5_rule_a_analysis.chain_features 중 판정·후보 필터 값): 점 수, 첫 점보다 위로 간 최대 거리, 봉우리 평균
class FlightChainSummary {
  const FlightChainSummary({
    required this.pointCount,
    required this.risePixels,
    required this.meanPeak,
  });

  static const FlightChainSummary empty = FlightChainSummary(
    pointCount: 0,
    risePixels: 0,
    meanPeak: 0,
  );

  final int pointCount;
  // 첫 점 y - 가장 높은 점 y (프레임 원본 px, 화면 위 = y 감소)
  final double risePixels;
  final double meanPeak;

  /// 연쇄 점(프레임 순, 프레임 원본 좌표 y·봉우리 값) > 요약. 원본처럼 위로 거리 소수 1자리, 평균 소수 3자리 반올림
  static FlightChainSummary of(List<({double y, double probability})> points) {
    if (points.isEmpty) return empty;
    double highestY = points.first.y;
    double probabilitySum = 0;
    for (final ({double y, double probability}) point in points) {
      if (point.y < highestY) highestY = point.y;
      probabilitySum += point.probability;
    }
    return FlightChainSummary(
      pointCount: points.length,
      risePixels: _roundTo(points.first.y - highestY, 10),
      meanPeak: _roundTo(probabilitySum / points.length, 1000),
    );
  }

  /// 판정 우선순위의 비행 있음 (3점 이상)
  bool get hasFlight => pointCount >= BallModelSettings.minimumFlightPoints;

  /// 후보 노출 필터 통과 (점 8개 이상 + 위로 40px 이상 + 봉우리 평균 0.4 이상)
  bool get isCandidateFlight =>
      pointCount >= BallModelSettings.candidateMinimumFlightPoints &&
      risePixels >= BallModelSettings.candidateMinimumRisePixels &&
      meanPeak >= BallModelSettings.candidateMinimumMeanPeak;

  /// 약한 연쇄: 점 8개 미만 + 봉우리 평균 0.4 미만 (다시 잇기 대상, #430)
  bool get isWeak =>
      pointCount < BallModelSettings.candidateMinimumFlightPoints &&
      meanPeak < BallModelSettings.candidateMinimumMeanPeak;

  /// 약한 연쇄가 높이 솟음 = 공이 아닌 것을 이은 것 > 화면 점을 그리지 않음
  bool isWeakHighRise(int frameHeightPixels) =>
      isWeak &&
      risePixels >
          frameHeightPixels * BallModelSettings.weakFlightMaximumRiseRatio;

  static double _roundTo(double unrounded, int scale) =>
      (unrounded * scale).round() / scale;
}
