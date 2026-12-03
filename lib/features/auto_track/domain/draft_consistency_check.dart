import 'dart:math' as math;

import 'impact_candidate.dart';

/// 이어 그린 초안이 관측한 상승을 거스르는지 검사: 마지막 관측 시각에 관측보다 낮음, 최고점이 관측보다 낮음
/// 거스르면 초안을 버리고 관측 구간만 그림 (칩샷처럼 모델 가정이 안 맞는 샷)
abstract final class DraftConsistencyCheck {
  // 허용 오차 (화면 높이 비율, 아래 방향)
  static const double maximumDropBelowObserved = 0.04;

  static bool isConsistentWithObserved(
    List<TimedScreenPoint> draftPoints,
    List<TimedScreenPoint> observedPoints,
  ) {
    if (draftPoints.isEmpty || observedPoints.isEmpty) return true;
    // 화면 y 는 아래가 큼
    final double draftTop = draftPoints.map((p) => p.y).reduce(math.min);
    final double observedTop = observedPoints.map((p) => p.y).reduce(math.min);
    if (draftTop - observedTop > maximumDropBelowObserved) return false;
    // 초반 점은 임팩트 시각 오차에 민감해 마지막 관측 시각만 비교
    final TimedScreenPoint lastObserved = observedPoints.last;
    final double? draftY = _interpolateY(draftPoints, lastObserved.timeSeconds);
    return draftY == null ||
        draftY - lastObserved.y <= maximumDropBelowObserved;
  }

  /// 시각의 초안 높이 (초안 범위 밖이면 null)
  static double? _interpolateY(
    List<TimedScreenPoint> draftPoints,
    double timeSeconds,
  ) {
    for (int index = 1; index < draftPoints.length; index++) {
      final TimedScreenPoint before = draftPoints[index - 1];
      final TimedScreenPoint after = draftPoints[index];
      if (timeSeconds < before.timeSeconds || timeSeconds > after.timeSeconds) {
        continue;
      }
      final double span = after.timeSeconds - before.timeSeconds;
      final double ratio = span <= 0
          ? 0
          : (timeSeconds - before.timeSeconds) / span;
      return before.y + (after.y - before.y) * ratio;
    }
    return null;
  }
}
