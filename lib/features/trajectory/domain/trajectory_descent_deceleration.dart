import 'dart:math' as math;

/// 하강 구간 원근 감속: 시간 비율 > 진행 비율 (0 > 0, 1 > 1, 단조 증가)
/// 속도 g(τ) = (1 + b·τ)·e^(-κτ): 시작 속도 1(이음새 연속), 이후 감쇠, 착지 도달 시각 불변
class TrajectoryDescentDeceleration {
  const TrajectoryDescentDeceleration._();

  // 감쇠 세기: 하강 후반 절반의 평균 속도가 감속 없는 때의 약 0.66배 (실제 샷 10편 하강/상승 속도비 중앙값 0.57, 목표 0.6~0.7)
  static const double decayRate = 4;

  // 적분이 1(착지 시점 진행 1)이 되도록 정한 계수: ∫g = 1
  static final double _growthRate =
      (1 - (1 - math.exp(-decayRate)) / decayRate) *
      decayRate *
      decayRate /
      (1 - math.exp(-decayRate) * (1 + decayRate));

  /// 하강 시간 비율(0~1) > 진행 비율 (범위 밖은 끝값)
  static double progressOf(double timeRatio) {
    if (timeRatio <= 0) return 0;
    if (timeRatio >= 1) return 1;
    final double decay = math.exp(-decayRate * timeRatio);
    return (1 - decay) / decayRate +
        _growthRate *
            (1 - decay * (1 + decayRate * timeRatio)) /
            (decayRate * decayRate);
  }

  /// 꼬리 시간 비율 > 감속된 진행 비율: 정점(내려가기만 하면 시작) 앞은 그대로, 뒤는 하강 구간만 감속
  static double toDecelerated(
    double timeRatio, {
    required double apexProgress,
  }) {
    if (timeRatio <= apexProgress) return timeRatio;
    final double descentSpan = 1 - apexProgress;
    return apexProgress +
        descentSpan * progressOf((timeRatio - apexProgress) / descentSpan);
  }
}
