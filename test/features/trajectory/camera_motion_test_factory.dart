import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/scene_transform.dart';

/// 정규화 평행 이동 변환
SceneTransform createShift(double x, double y) =>
    SceneTransform(<double>[1, 0, x, 0, 1, y, 0, 0, 1]);

/// 0초 움직임 없음 > 1초에 먼 배경 (+0.1, 0), 지면 (+0.1, +0.05)·1.2배 이동한 카메라 (층 경계 0.5)
CameraMotionTrack createShiftTrack() => CameraMotionTrack(
  layerSplitRatio: 0.5,
  samples: <CameraMotionSample>[
    const CameraMotionSample(
      time: Duration.zero,
      far: SceneTransform.identity,
      ground: SceneTransform.identity,
    ),
    CameraMotionSample(
      time: const Duration(seconds: 1),
      far: createShift(0.1, 0),
      ground: SceneTransform(<double>[1.2, 0, 0.0, 0, 1.2, -0.11, 0, 0, 1]),
    ),
  ],
);
