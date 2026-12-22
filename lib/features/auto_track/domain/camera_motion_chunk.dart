import 'camera_motion_estimator.dart';
import 'camera_motion_settings.dart';
import 'camera_pose_checker.dart';
import 'camera_pose_linker.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';

/// 맞춤에 성공한 프레임과 그 포즈(임팩트 기준 > 프레임)
typedef CameraMatchedFrame = ({GrayFrame frame, CameraPose pose});

/// 묶음 추정 입력: 맞춤 기준 프레임과 그 포즈(임팩트 기준 > 맞춤 기준), 이어 갈 추정 상태(직전 포즈, 잇기 상태, 연속 실패 수), 이번 묶음 프레임(시간순)
class CameraMotionChunkInput {
  const CameraMotionChunkInput({
    required this.reference,
    required this.referencePose,
    required this.estimatorPose,
    required this.linkState,
    required this.failureCount,
    required this.frames,
    this.lastGood,
  });

  final GrayFrame reference;
  final CameraPose referencePose;
  final CameraPose estimatorPose;
  final CameraPoseLinkState linkState;
  final int failureCount;
  final List<GrayFrame> frames;
  // 직전 성공 프레임과 포즈 (null = 맞춤 기준이 곧 직전 성공)
  final CameraMatchedFrame? lastGood;
}

/// 묶음 추정 결과: 프레임별 쓸 포즈(임팩트 기준, 실패한 프레임은 null, 멈추면 그 앞까지), 다음 묶음에 넘길 상태(맞춤 기준 포함), 멈춤 여부
class CameraMotionChunkOutput {
  const CameraMotionChunkOutput({
    required this.poses,
    required this.reference,
    required this.referencePose,
    required this.estimatorPose,
    required this.linkState,
    required this.failureCount,
    required this.isStopped,
    this.lastGood,
  });

  final List<CameraPose?> poses;
  final GrayFrame reference;
  final CameraPose referencePose;
  final CameraPose estimatorPose;
  final CameraPoseLinkState linkState;
  final int failureCount;
  final bool isStopped;
  final CameraMatchedFrame? lastGood;
}

/// 프레임 묶음 카메라 움직임 (#135, isolate에서 실행): 추정 > 확인 > 잇기 > 임팩트 기준으로 합성
/// 두 층 모두 실패하면 직전 성공 프레임에 다시 맞춤, 그래도 실패한 프레임은 버림(앞뒤 표본 보간), 연속 실패가 상한에 닿으면 멈춤
/// 맞춤 기준과 겹치는 영역이 줄면 그 프레임을 새 맞춤 기준으로 바꿔 이어 감 (공을 따라 빠르게 도는 카메라, #238)
/// 전체 프레임을 한 번에 들고 있지 않도록 묶음마다 상태를 넘겨 이어 감
abstract final class CameraMotionChunk {
  // 멈추는 연속 실패 수 (3프레임 간격 기준 약 0.3초)
  static const int maximumConsecutiveFailures = 3;
  // 겹침 비율을 재는 격자 한 변 점 수 (맞춤 기준 화면에 고르게)
  static const int overlapGridSide = 20;

  static CameraMotionChunkOutput estimate(CameraMotionChunkInput input) {
    GrayFrame reference = input.reference;
    CameraPose referencePose = input.referencePose;
    CameraMotionEstimator estimator = CameraMotionEstimator(
      reference,
      start: input.estimatorPose,
    );
    CameraPoseChecker checker = CameraPoseChecker(reference);
    final List<CameraPose?> poses = <CameraPose?>[];
    CameraPose estimatorPose = input.estimatorPose;
    CameraPoseLinkState linkState = input.linkState;
    int failureCount = input.failureCount;
    CameraMatchedFrame? lastGood = input.lastGood;
    for (final GrayFrame frame in input.frames) {
      _Match match = _match(estimator, checker, frame, linkState);
      // 실패 > 직전 성공 프레임을 새 기준으로 한 번 더 (합격 기준 동일, 성공할 때만 기준 교체, #395)
      final CameraMatchedFrame? fallback = lastGood;
      if (match.linked == null && fallback != null) {
        final CameraMotionEstimator retryEstimator = CameraMotionEstimator(
          fallback.frame,
        );
        final CameraPoseChecker retryChecker = CameraPoseChecker(
          fallback.frame,
        );
        final _Match retried = _match(
          retryEstimator,
          retryChecker,
          frame,
          CameraPoseLinker.initialState,
        );
        if (retried.linked != null) {
          reference = fallback.frame;
          referencePose = fallback.pose;
          estimator = retryEstimator;
          checker = retryChecker;
          match = retried;
          lastGood = null;
        }
      }
      estimatorPose = match.estimated;
      final CameraPose? linked = match.linked;
      linkState = match.linkState;
      failureCount = linked == null ? failureCount + 1 : 0;
      if (linked == null) {
        poses.add(null);
      } else {
        // 맞춤 기준 > 프레임 포즈를 임팩트 기준 > 프레임으로 합성
        final CameraPose combined = (
          far: linked.far.after(referencePose.far),
          ground: linked.ground.after(referencePose.ground),
        );
        poses.add(combined);
        lastGood = (frame: frame, pose: combined);
        // 겹침 부족 > 이 프레임을 새 맞춤 기준으로 (새 기준에서 두 층 모두 움직임 없음: 잇기 상태·추정 시작값 초기화)
        if (_isOverlapShort(linked, frame)) {
          reference = frame;
          referencePose = combined;
          estimator = CameraMotionEstimator(reference);
          checker = CameraPoseChecker(reference);
          estimatorPose = CameraMotionEstimator.identityPose;
          linkState = CameraPoseLinker.initialState;
          // 이 프레임이 곧 맞춤 기준
          lastGood = null;
        }
      }
      if (failureCount >= maximumConsecutiveFailures) break;
    }
    return CameraMotionChunkOutput(
      poses: poses,
      reference: reference,
      referencePose: referencePose,
      estimatorPose: estimatorPose,
      linkState: linkState,
      failureCount: failureCount,
      isStopped: failureCount >= maximumConsecutiveFailures,
      lastGood: lastGood,
    );
  }

  /// 프레임 하나 맞춤: 추정 > 층별 확인 > 잇기 (믿을 층이 없으면 linked = null)
  static _Match _match(
    CameraMotionEstimator estimator,
    CameraPoseChecker checker,
    GrayFrame frame,
    CameraPoseLinkState linkState,
  ) {
    final CameraPose estimated = estimator.estimate(frame);
    final ({LayerCheck far, LayerCheck ground}) check = checker.check(
      frame,
      estimated,
    );
    final (
      CameraPose? linked,
      CameraPoseLinkState nextState,
    ) = CameraPoseLinker.link(
      estimated,
      linkState,
      isFarReliable: CameraPoseChecker.isLayerReliable(check.far),
      isGroundReliable: CameraPoseChecker.isLayerReliable(check.ground),
    );
    return (estimated: estimated, linked: linked, linkState: nextState);
  }

  /// 두 층 중 하나라도 맞춤 기준 화면이 프레임 안에 남은 비율이 하한 아래인지
  static bool _isOverlapShort(CameraPose pose, GrayFrame frame) =>
      _overlapRatio(pose.far, frame) <
          CameraMotionSettings.minimumReferenceOverlapRatio ||
      _overlapRatio(pose.ground, frame) <
          CameraMotionSettings.minimumReferenceOverlapRatio;

  /// 맞춤 기준 화면 격자 점 > 프레임 좌표로 옮겨 화면 안에 남은 비율
  static double _overlapRatio(PlaneTransform transform, GrayFrame frame) {
    int insideCount = 0;
    for (int row = 0; row < overlapGridSide; row++) {
      for (int column = 0; column < overlapGridSide; column++) {
        final ({double x, double y}) moved = transform.apply(
          (column + 0.5) * frame.width / overlapGridSide,
          (row + 0.5) * frame.height / overlapGridSide,
        );
        if (moved.x >= 0 &&
            moved.x < frame.width &&
            moved.y >= 0 &&
            moved.y < frame.height) {
          insideCount++;
        }
      }
    }
    return insideCount / (overlapGridSide * overlapGridSide);
  }
}

typedef _Match = ({
  CameraPose estimated,
  CameraPose? linked,
  CameraPoseLinkState linkState,
});
