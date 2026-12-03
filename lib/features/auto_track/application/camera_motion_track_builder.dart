import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/domain/camera_motion_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_motion_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/scene_transform.dart';

/// 한 프레임의 추정 포즈와 그 시각
typedef TimedCameraPose = ({Duration time, CameraPose pose});

/// 추정 포즈(화소 단위) > 저장하는 카메라 움직임(정규화 좌표) (#135, 단일 변환 지점)
/// 첫 표본 = 기준 프레임(움직임 없음). 쓸 포즈가 없거나 움직임이 1px 미만이면 null (화면 고정)
abstract final class CameraMotionTrackBuilder {
  // 고정 카메라로 보는 최대 움직임 (원본 px)
  static const double stillCameraPixels = 1;
  // 움직임을 재는 정규화 점: 네 모서리 근처와 가운데
  static const List<Offset> _probePositions = <Offset>[
    Offset(0.1, 0.1),
    Offset(0.9, 0.1),
    Offset(0.5, 0.5),
    Offset(0.1, 0.9),
    Offset(0.9, 0.9),
  ];

  static CameraMotionTrack? build({
    required Duration referenceTime,
    required List<TimedCameraPose> poses,
    required int frameWidth,
    required int frameHeight,
  }) {
    if (poses.isEmpty) return null;
    final List<CameraMotionSample> samples = <CameraMotionSample>[
      CameraMotionSample(
        time: referenceTime,
        far: SceneTransform.identity,
        ground: SceneTransform.identity,
      ),
      for (final TimedCameraPose timedPose in poses)
        CameraMotionSample(
          time: timedPose.time,
          far: toSceneTransform(timedPose.pose.far, frameWidth, frameHeight),
          ground: toSceneTransform(
            timedPose.pose.ground,
            frameWidth,
            frameHeight,
          ),
        ),
    ];
    if (!_hasMotion(samples, frameWidth, frameHeight)) return null;
    return CameraMotionTrack(
      samples: samples,
      layerSplitRatio: CameraMotionSettings.layerSplitRatio,
    );
  }

  /// 화소 변환 M > 정규화 변환 S^-1·M·S (S = 화면 크기 배율)
  static SceneTransform toSceneTransform(
    PlaneTransform transform,
    int frameWidth,
    int frameHeight,
  ) {
    final List<double> m = transform.matrix;
    final double width = frameWidth.toDouble(), height = frameHeight.toDouble();
    return SceneTransform(<double>[
      m[0],
      m[1] * height / width,
      m[2] / width,
      m[3] * width / height,
      m[4],
      m[5] / height,
      m[6] * width,
      m[7] * height,
      m[8],
    ]);
  }

  /// 어느 표본·층이든 재는 점이 1px 이상 움직였는지
  static bool _hasMotion(
    List<CameraMotionSample> samples,
    int frameWidth,
    int frameHeight,
  ) {
    for (final CameraMotionSample sample in samples) {
      for (final SceneTransform transform in <SceneTransform>[
        sample.far,
        sample.ground,
      ]) {
        for (final Offset probe in _probePositions) {
          final Offset moved = transform.apply(probe) - probe;
          final double movedPixels = math.sqrt(
            math.pow(moved.dx * frameWidth, 2) +
                math.pow(moved.dy * frameHeight, 2),
          );
          if (movedPixels >= stillCameraPixels) return true;
        }
      }
    }
    return false;
  }
}
