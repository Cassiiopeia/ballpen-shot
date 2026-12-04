import 'camera_motion_estimator.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';

/// 정합 입력: 창 프레임 저해상도 회색(시간순, 첫 장 = 기준), 저해상도 > 원본 배율
typedef AddressRegistrationInput = ({
  List<GrayFrame> motionFrames,
  int motionScale,
});

/// 어드레스 창 카메라 보정: 첫 프레임 기준 지면 변환 (원본: extract.calibrated_band, M1 지면 원근 보정)
/// 저해상도에서 맞춘 변환 > 원본 좌표 변환 (기준 좌표 > 그 프레임 좌표)
abstract final class AddressWindowRegistration {
  static List<PlaneTransform> register(AddressRegistrationInput input) {
    final List<GrayFrame> frames = input.motionFrames;
    final CameraMotionEstimator estimator = CameraMotionEstimator(frames.first);
    return <PlaneTransform>[
      PlaneTransform.identity,
      for (final GrayFrame frame in frames.skip(1))
        _enlarge(estimator.estimate(frame).ground, input.motionScale),
    ];
  }

  /// 저해상도 좌표 변환 > 원본 좌표 변환
  static PlaneTransform _enlarge(PlaneTransform small, int scale) {
    final List<double> m = small.matrix;
    return PlaneTransform(<double>[
      m[0],
      m[1],
      m[2] * scale,
      m[3],
      m[4],
      m[5] * scale,
      m[6] / scale,
      m[7] / scale,
      m[8],
    ]);
  }
}
