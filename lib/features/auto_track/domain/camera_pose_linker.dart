import 'camera_motion_estimator.dart';
import 'plane_transform.dart';

/// 포즈 잇기 상태: 층 차이(지면 = 먼 배경 > 차이, 기준 좌표), 층별 대체 여부
typedef CameraPoseLinkState = ({
  PlaneTransform layerOffset,
  bool isFarReplaced,
  bool isGroundReplaced,
});

/// 확인 결과로 쓸 포즈 고르기 (#135)
/// 두 층 맞음 > 그대로(층 차이 갱신), 한 층 실패 > 그 층을 다른 층 + 마지막 층 차이로 대체(이후 계속 대체)
/// 두 층 모두 실패(대체한 층이 남은 층과 함께 실패 포함) > null = 이 프레임 버림 (상태 그대로)
/// 한 번 실패한 층을 다시 쓰지 않음: 판정이 오락가락할 때 선이 튀지 않게
abstract final class CameraPoseLinker {
  static const CameraPoseLinkState initialState = (
    layerOffset: PlaneTransform.identity,
    isFarReplaced: false,
    isGroundReplaced: false,
  );

  /// 포즈 하나 잇기: (쓸 포즈, 다음 상태). 쓸 포즈가 null이면 버림
  static (CameraPose?, CameraPoseLinkState) link(
    CameraPose pose,
    CameraPoseLinkState state, {
    required bool isFarReliable,
    required bool isGroundReliable,
  }) {
    final bool isFarUsable = isFarReliable && !state.isFarReplaced;
    final bool isGroundUsable = isGroundReliable && !state.isGroundReplaced;
    if (isFarUsable && isGroundUsable) {
      return (
        pose,
        (
          layerOffset: pose.far.inverted.after(pose.ground),
          isFarReplaced: false,
          isGroundReplaced: false,
        ),
      );
    }
    if (isFarUsable) {
      return (
        (far: pose.far, ground: pose.far.after(state.layerOffset)),
        (
          layerOffset: state.layerOffset,
          isFarReplaced: false,
          isGroundReplaced: true,
        ),
      );
    }
    if (isGroundUsable) {
      return (
        (
          far: pose.ground.after(state.layerOffset.inverted),
          ground: pose.ground,
        ),
        (
          layerOffset: state.layerOffset,
          isFarReplaced: true,
          isGroundReplaced: false,
        ),
      );
    }
    return (null, state);
  }
}
