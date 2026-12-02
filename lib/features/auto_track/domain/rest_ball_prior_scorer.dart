import 'dart:math' as math;

import 'rest_ball.dart';

/// 정지 공 후보 사전 점수: 위치(티·매트 쪽), 크기 일관성, 정지 시간
/// 소리 없이 구간 순위를 정하는 용도 (영상 안 사라진 공들끼리 상대 비교)
abstract final class RestBallPriorScorer {
  // 가중치 합 1: 위치, 크기 일관성, 정지 시간
  static const double positionWeight = 0.4;
  static const double sizeWeight = 0.3;
  static const double restDurationWeight = 0.3;
  // 위치 점수 안 비중: 화면 아래쪽(티·매트는 화면 아래), 가로 중앙
  static const double lowerPositionShare = 0.6;
  static const double centerPositionShare = 0.4;
  // 이 시간(초) 이상 정지하면 정지 시간 만점
  static const double fullRestSeconds = 3;

  /// 0..1 (높을수록 스윙 전 어드레스 공일 가능성이 큼)
  static double score({
    required RestBall restBall,
    required double medianDiameter,
    required double restSeconds,
    required int frameWidth,
    required int frameHeight,
  }) {
    final double positionScore =
        lowerPositionShare * (restBall.centerY / frameHeight).clamp(0.0, 1.0) +
        centerPositionShare *
            (1 - 2 * ((restBall.centerX / frameWidth) - 0.5).abs()).clamp(
              0.0,
              1.0,
            );
    final double sizeScore =
        math.min(restBall.diameter, medianDiameter) /
        math.max(math.max(restBall.diameter, medianDiameter), 1e-6);
    final double restDurationScore = math.min(1, restSeconds / fullRestSeconds);
    return positionWeight * positionScore +
        sizeWeight * sizeScore +
        restDurationWeight * restDurationScore;
  }

  /// 후보들의 지름 중앙값 (비어 있으면 0)
  static double medianDiameter(List<RestBall> restBalls) {
    if (restBalls.isEmpty) return 0;
    final List<double> diameters = <double>[
      for (final RestBall restBall in restBalls) restBall.diameter,
    ]..sort();
    return diameters[diameters.length ~/ 2];
  }
}
