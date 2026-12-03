import 'camera_motion_estimator.dart';
import 'frame_warper.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';

/// 비행 점 추적의 카메라 변환: 순번마다 기준 좌표 > 그 순번 프레임 좌표 (먼 배경, 기준 프레임 직접 정합)
/// 기준 앞 순번은 모았다가 기준이 오면 거꾸로, 뒤 순번은 기준부터 차례로
class FlightCameraRegistration {
  FlightCameraRegistration(this.referenceSample);

  // 정합 축소 배수 (1 = 원본: 2배 축소는 흔들리는 영상에서 오정합, 정답 6편 비교)
  static const int shrinkFactor = 1;

  final int referenceSample;
  final Map<int, PlaneTransform> transforms = <int, PlaneTransform>{};
  // 기준 프레임 앞 영역 (기준이 오면 거꾸로 정합)
  final List<GrayFrame> _beforeReference = <GrayFrame>[];
  CameraMotionEstimator? _forwardEstimator;

  /// 순번 하나의 영역 추가 > 변환 기록 (기준 앞이면 기준이 올 때까지 보류)
  void add(int sample, GrayFrame brightness) {
    final GrayFrame small = shrinkFactor == 1
        ? brightness
        : FrameWarper.shrink(brightness, shrinkFactor);
    if (sample < referenceSample) {
      _beforeReference.add(small);
      return;
    }
    if (_forwardEstimator == null) {
      _forwardEstimator = CameraMotionEstimator(small);
      transforms[sample] = PlaneTransform.identity;
      final CameraMotionEstimator backward = CameraMotionEstimator(small);
      for (final (int position, GrayFrame earlier)
          in _beforeReference.reversed.indexed) {
        transforms[sample - 1 - position] = _enlarge(
          backward.estimateFar(earlier),
        );
      }
      _beforeReference.clear();
      return;
    }
    transforms[sample] = _enlarge(_forwardEstimator!.estimateFar(small));
  }

  /// 축소 좌표 변환 > 영역 좌표 변환
  static PlaneTransform _enlarge(PlaneTransform small) {
    if (shrinkFactor == 1) return small;
    final List<double> m = small.matrix;
    return PlaneTransform(<double>[
      m[0],
      m[1],
      m[2] * shrinkFactor,
      m[3],
      m[4],
      m[5] * shrinkFactor,
      m[6] / shrinkFactor,
      m[7] / shrinkFactor,
      m[8],
    ]);
  }
}
