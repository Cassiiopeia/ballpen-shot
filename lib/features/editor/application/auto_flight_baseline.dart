import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 자동 감지 타구의 원래 모습: 임팩트 시각별로 기억해 두었다가 "자동 결과로 복원"에 씀
/// 기억 시점 3곳: 편집을 연 때(그때 모습이 기준), 자동 감지·후보 타구가 추가된 때, 착지 자동 완성이 붙은 때
class AutoFlightBaseline {
  final Map<Duration, BallFlight> _flightByImpactTime =
      <Duration, BallFlight>{};

  /// 임팩트 시각이 있는(자동 감지) 타구만 기억 (같은 시각은 덮어씀)
  void remember(Iterable<BallFlight> flights) {
    for (final BallFlight flight in flights) {
      final Duration? impactTime = flight.impactTime;
      if (impactTime != null) _flightByImpactTime[impactTime] = flight;
    }
  }

  void clear() => _flightByImpactTime.clear();

  /// 같은 임팩트 시각으로 기억한 원래 타구 (직접 찍은 타구·기억 없음은 null)
  BallFlight? of(BallFlight flight) {
    final Duration? impactTime = flight.impactTime;
    return impactTime == null ? null : _flightByImpactTime[impactTime];
  }

  /// 점이 바뀐 자동 감지 타구의 원래 모습 (안 바뀌었거나 기억이 없으면 null)
  BallFlight? originalIfEdited(BallFlight flight) {
    final BallFlight? original = of(flight);
    return original != null && !listEquals(original.points, flight.points)
        ? original
        : null;
  }

  bool isEdited(BallFlight flight) => originalIfEdited(flight) != null;

  /// 기억한 원래 모습이 before와 같으면 after로 바꿔 기억 (#326 자동 착지 완성도 자동 결과)
  void replaceIfUnchanged(BallFlight before, BallFlight after) {
    final BallFlight? original = of(before);
    if (original != null && listEquals(original.points, before.points)) {
      remember(<BallFlight>[after]);
    }
  }
}
