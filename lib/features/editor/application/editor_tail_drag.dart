import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';

/// 예측 꼬리 끌기 (#249, #312, #326): 착지 점 > 꼬리 다시 그림·붙임, 꼬리 모양 점 > 정점 옮김
/// 끌기 시작 때 타구와 점을 기억해 끌기 중 매번 그 모습에서 다시 계산 (꼬리 점 끌기가 아니면 기억 없음)
class EditorTailDrag {
  BallFlight? _baseFlight;
  int? _pointIndex;

  /// 끄는 점이 착지 점인지 (옮긴 뒤 선택을 새 착지 점으로)
  bool get isLandingDrag =>
      _pointIndex != null && _pointIndex == _baseFlight?.landingIndex;

  /// 끌기 시작: 착지·꼬리 모양 점이면 타구와 점 기억
  void begin(BallFlight? selectedFlight, int pointIndex) {
    final bool isTailPoint =
        pointIndex == selectedFlight?.landingIndex ||
        pointIndex == selectedFlight?.tailShapeIndex;
    _baseFlight = isTailPoint ? selectedFlight : null;
    _pointIndex = isTailPoint ? pointIndex : null;
  }

  void end() {
    _baseFlight = null;
    _pointIndex = null;
  }

  /// 꼬리 점이면 옮긴 타구, 아니면 null (끌기 밖의 이동은 선택한 타구 기준)
  /// latestLandingTime: 착지 시각 상한 (영상 끝)
  BallFlight? moveTo(
    BallFlight? selectedFlight,
    int pointIndex,
    Offset storedPosition, {
    Duration? latestLandingTime,
  }) {
    final BallFlight? baseFlight = _baseFlight ?? selectedFlight;
    if (baseFlight == null) return null;
    final int movedIndex = _pointIndex ?? pointIndex;
    if (movedIndex == baseFlight.landingIndex) {
      return TrajectoryLandingBend.moveLanding(
        baseFlight,
        storedPosition,
        latestLandingTime: latestLandingTime,
      );
    }
    if (movedIndex == baseFlight.tailShapeIndex) {
      return TrajectoryLandingBend.moveTailShape(
        baseFlight,
        movedIndex,
        storedPosition,
      );
    }
    return null;
  }
}
