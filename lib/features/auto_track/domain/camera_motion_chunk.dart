import 'camera_motion_estimator.dart';
import 'camera_pose_checker.dart';
import 'camera_pose_linker.dart';
import 'gray_frame.dart';

/// 묶음 추정 입력: 기준 프레임, 이어 갈 추정 상태(직전 포즈, 잇기 상태, 연속 실패 수), 이번 묶음 프레임(시간순)
class CameraMotionChunkInput {
  const CameraMotionChunkInput({
    required this.reference,
    required this.estimatorPose,
    required this.linkState,
    required this.failureCount,
    required this.frames,
  });

  final GrayFrame reference;
  final CameraPose estimatorPose;
  final CameraPoseLinkState linkState;
  final int failureCount;
  final List<GrayFrame> frames;
}

/// 묶음 추정 결과: 프레임별 쓸 포즈(실패한 프레임은 null, 멈추면 그 앞까지), 다음 묶음에 넘길 상태, 멈춤 여부
class CameraMotionChunkOutput {
  const CameraMotionChunkOutput({
    required this.poses,
    required this.estimatorPose,
    required this.linkState,
    required this.failureCount,
    required this.isStopped,
  });

  final List<CameraPose?> poses;
  final CameraPose estimatorPose;
  final CameraPoseLinkState linkState;
  final int failureCount;
  final bool isStopped;
}

/// 프레임 묶음 카메라 움직임 (#135, isolate에서 실행): 추정 > 확인 > 잇기
/// 두 층 모두 실패한 프레임은 버림(앞뒤 표본 보간), 연속 실패가 상한에 닿으면 멈춤
/// 전체 프레임을 한 번에 들고 있지 않도록 묶음마다 상태를 넘겨 이어 감
abstract final class CameraMotionChunk {
  // 멈추는 연속 실패 수 (3프레임 간격 기준 약 0.3초)
  static const int maximumConsecutiveFailures = 3;

  static CameraMotionChunkOutput estimate(CameraMotionChunkInput input) {
    final CameraMotionEstimator estimator = CameraMotionEstimator(
      input.reference,
      start: input.estimatorPose,
    );
    final CameraPoseChecker checker = CameraPoseChecker(input.reference);
    final List<CameraPose?> poses = <CameraPose?>[];
    CameraPose estimatorPose = input.estimatorPose;
    CameraPoseLinkState linkState = input.linkState;
    int failureCount = input.failureCount;
    for (final GrayFrame frame in input.frames) {
      estimatorPose = estimator.estimate(frame);
      final ({LayerCheck far, LayerCheck ground}) check = checker.check(
        frame,
        estimatorPose,
      );
      final (
        CameraPose? linked,
        CameraPoseLinkState nextState,
      ) = CameraPoseLinker.link(
        estimatorPose,
        linkState,
        isFarReliable: CameraPoseChecker.isLayerReliable(check.far),
        isGroundReliable: CameraPoseChecker.isLayerReliable(check.ground),
      );
      poses.add(linked);
      linkState = nextState;
      failureCount = linked == null ? failureCount + 1 : 0;
      if (failureCount >= maximumConsecutiveFailures) break;
    }
    return CameraMotionChunkOutput(
      poses: poses,
      estimatorPose: estimatorPose,
      linkState: linkState,
      failureCount: failureCount,
      isStopped: failureCount >= maximumConsecutiveFailures,
    );
  }
}
