/// 시각 > 진행률(0..1) 단조 보간: 점마다 (시각, 진행률)을 지나는 단조 3차 Hermite (Fritsch-Carlson)
/// 속도가 연속이고 진행률이 시각에 따라 줄지 않음 (되감김 없음)
class MonotoneProgressMap {
  /// times(초): 엄격히 증가, progresses: 비감소, 둘 다 2개 이상
  /// isLaunchStart: 첫 점이 타구 순간 (다음 점까지 비어 있으면 처음을 빠르게)
  MonotoneProgressMap(
    this._times,
    this._progresses, {
    bool isLaunchStart = false,
  }) : _slopes = _buildSlopes(_times, _progresses) {
    if (isLaunchStart && _times[1] - _times[0] >= _launchGapSeconds) {
      _slopes[0] =
          _launchSpeedGain *
          (_progresses[1] - _progresses[0]) /
          (_times[1] - _times[0]);
    }
  }

  // 타구 뒤 첫 점까지 이 시간 이상 비면 빈 구간 (초)
  static const double _launchGapSeconds = 0.15;
  // 빈 구간의 출발 속도 (구간 평균의 배수, 단조를 지키는 상한 3 이하): 공은 맞은 직후가 가장 빠름
  static const double _launchSpeedGain = 2.8;

  final List<double> _times;
  final List<double> _progresses;
  final List<double> _slopes;

  /// 시각(초) > 진행률. 범위 밖은 양 끝 값
  double progressAt(double time) {
    if (time <= _times.first) return _progresses.first;
    if (time >= _times.last) return _progresses.last;
    int intervalIndex = 0;
    while (_times[intervalIndex + 1] < time) {
      intervalIndex++;
    }
    final double intervalSeconds =
        _times[intervalIndex + 1] - _times[intervalIndex];
    final double ratio = (time - _times[intervalIndex]) / intervalSeconds;
    final double ratioSquared = ratio * ratio;
    final double ratioCubed = ratioSquared * ratio;
    final double lower = _progresses[intervalIndex];
    final double upper = _progresses[intervalIndex + 1];
    final double interpolatedProgress =
        (2 * ratioCubed - 3 * ratioSquared + 1) * lower +
        (ratioCubed - 2 * ratioSquared + ratio) *
            intervalSeconds *
            _slopes[intervalIndex] +
        (-2 * ratioCubed + 3 * ratioSquared) * upper +
        (ratioCubed - ratioSquared) *
            intervalSeconds *
            _slopes[intervalIndex + 1];
    // 부동소수 오차로 구간 값을 벗어나지 않게
    return interpolatedProgress.clamp(lower, upper);
  }

  /// 점별 접선 기울기: 이웃 구간 기울기의 가중 조화 평균 (부호가 다르거나 0이면 0)
  static List<double> _buildSlopes(
    List<double> times,
    List<double> progresses,
  ) {
    final int count = times.length;
    final List<double> intervalSlopes = <double>[
      for (int index = 0; index < count - 1; index++)
        (progresses[index + 1] - progresses[index]) /
            (times[index + 1] - times[index]),
    ];
    if (count == 2) return <double>[intervalSlopes[0], intervalSlopes[0]];
    final List<double> slopes = List<double>.filled(count, 0);
    for (int index = 1; index < count - 1; index++) {
      final double before = intervalSlopes[index - 1];
      final double after = intervalSlopes[index];
      if (before * after <= 0) continue;
      final double beforeSeconds = times[index] - times[index - 1];
      final double afterSeconds = times[index + 1] - times[index];
      final double beforeWeight = 2 * afterSeconds + beforeSeconds;
      final double afterWeight = afterSeconds + 2 * beforeSeconds;
      slopes[index] =
          (beforeWeight + afterWeight) /
          (beforeWeight / before + afterWeight / after);
    }
    slopes[0] = _endSlope(
      times[1] - times[0],
      times[2] - times[1],
      intervalSlopes[0],
      intervalSlopes[1],
    );
    slopes[count - 1] = _endSlope(
      times[count - 1] - times[count - 2],
      times[count - 2] - times[count - 3],
      intervalSlopes[count - 2],
      intervalSlopes[count - 3],
    );
    return slopes;
  }

  /// 끝점 기울기 (3점 공식, 단조 유지를 위해 부호·크기 제한)
  static double _endSlope(
    double nearSeconds,
    double farSeconds,
    double nearSlope,
    double farSlope,
  ) {
    double slope =
        ((2 * nearSeconds + farSeconds) * nearSlope - nearSeconds * farSlope) /
        (nearSeconds + farSeconds);
    if (slope * nearSlope <= 0) {
      slope = 0;
    } else if (nearSlope * farSlope <= 0 && slope.abs() > 3 * nearSlope.abs()) {
      slope = 3 * nearSlope;
    }
    return slope;
  }
}
