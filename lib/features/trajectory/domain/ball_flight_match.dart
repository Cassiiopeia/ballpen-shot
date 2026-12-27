import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 두 타구 비교: 같은 타격인지, 그려지는 선까지 같은지
extension BallFlightMatch on BallFlight {
  // 같은 타구로 볼 타격 시각 차이 (ImpactConfidenceScorer.sameMomentSeconds 와 같은 값)
  static const Duration _sameImpactTolerance = Duration(milliseconds: 100);

  // 같은 선으로 볼 화면 비율 좌표 거리, 비교 지점 수
  static const double _sameLineTolerance = 0.01;
  static const int _sameLineSampleCount = 20;

  /// 타격 시각이 같은 타구 (시각이 없으면 항상 다름)
  bool isSameImpactAs(BallFlight other) {
    final Duration? own = impactTime;
    final Duration? others = other.impactTime;
    return own != null &&
        others != null &&
        (own - others).abs() <= _sameImpactTolerance;
  }

  /// 타격 시각이 같고 선 전체가 사실상 겹침
  bool isSameLineAs(BallFlight other) {
    if (!isSameImpactAs(other) || points.isEmpty || other.points.isEmpty) {
      return false;
    }
    for (int index = 0; index <= _sameLineSampleCount; index++) {
      final double progress = index / _sameLineSampleCount;
      final double distance =
          (curve.positionAtProgress(progress) -
                  other.curve.positionAtProgress(progress))
              .distance;
      if (distance > _sameLineTolerance) return false;
    }
    return true;
  }
}
