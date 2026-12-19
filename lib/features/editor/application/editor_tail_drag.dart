import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/perspective_landing_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';

/// 착지 점 끌기 (#249, #312, #625): 착지 점 > 꼬리 다시 그림·붙임 (예측 구간 손잡이는 착지만)
/// 끌기 시작 때 타구를 기억해 끌기 중 매번 그 모습에서 다시 계산 (착지 끌기가 아니면 기억 없음)
class EditorTailDrag {
  BallFlight? _baseFlight;
  int? _pointIndex;

  /// 착지 끌기 중인지 (끌기 중 꼬리 점 수가 바뀌어도 끌기 시작 타구 기준으로 계속)
  bool get isLandingDrag => _pointIndex != null;

  /// 끌기 시작: 착지 점이면 타구와 점 기억
  void begin(BallFlight? selectedFlight, int pointIndex) {
    final bool isLandingPoint = pointIndex == selectedFlight?.landingIndex;
    _baseFlight = isLandingPoint ? selectedFlight : null;
    _pointIndex = isLandingPoint ? pointIndex : null;
  }

  void end() {
    _baseFlight = null;
    _pointIndex = null;
  }

  /// 착지 점이면 옮긴 타구, 아니면 null (끌기 밖의 이동은 선택한 타구 기준)
  /// videoAspectRatio: 영상 가로/세로 (착지 꼬리 3D 다시 맞춤용)
  BallFlight? moveTo(
    BallFlight? selectedFlight,
    int pointIndex,
    Offset storedPosition, {
    double? videoAspectRatio,
  }) {
    final BallFlight? baseFlight = _baseFlight ?? selectedFlight;
    if (baseFlight == null) return null;
    if ((_pointIndex ?? pointIndex) != baseFlight.landingIndex) return null;
    return TrajectoryLandingBend.moveLanding(
      baseFlight,
      storedPosition,
      buildPhysicalTail: videoAspectRatio == null
          ? null
          : (BallFlight flight, Offset landing) =>
                PerspectiveLandingTail.toTailPoints(
                  flight,
                  landing,
                  videoAspectRatio: videoAspectRatio,
                ),
    );
  }
}
