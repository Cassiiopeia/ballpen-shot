import 'feature_frame_aligner.dart';
import 'feature_registration_chain.dart';
import 'frame_warper.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';

/// 비행 추적(모델 경로 비행 상자·규칙 경로 점 추적)의 카메라 변환: 순번마다 기준 좌표 > 그 순번 프레임 좌표 (원본: flightlib camera_transforms)
/// 1/4 축소 > 코너 LK·RANSAC 닮음 정합 사슬 (기준 뒤는 차례로, 앞은 모았다가 기준이 오면 거꾸로) > 원본 배율 변환
class FlightFeatureRegistration {
  FlightFeatureRegistration(this.referenceSample);

  // 정합 축소 배수 (flightlib SHIFT_SCALE)
  static const int shrinkFactor = 4;

  final int referenceSample;
  final Map<int, PlaneTransform> transforms = <int, PlaneTransform>{};
  // 기준 앞 축소 영역 (기준이 오면 거꾸로 정합)
  final List<GrayFrame> _beforeReference = <GrayFrame>[];
  FeatureRegistrationChain? _forwardChain;

  /// 순번 하나의 밝기 영역 추가 > 변환 기록 (기준 앞이면 기준이 올 때까지 보류)
  void add(int sample, GrayFrame brightness) {
    final GrayFrame small = FrameWarper.shrink(brightness, shrinkFactor);
    if (sample < referenceSample) {
      _beforeReference.add(small);
      return;
    }
    final FeatureRegistrationChain? forwardChain = _forwardChain;
    if (forwardChain != null) {
      transforms[sample] = _enlarge(forwardChain.add(small));
      return;
    }
    final FeatureAlignmentFrame reference = FeatureAlignmentFrame(small);
    _forwardChain = FeatureRegistrationChain(reference);
    transforms[sample] = PlaneTransform.identity;
    final FeatureRegistrationChain backwardChain = FeatureRegistrationChain(
      reference,
    );
    for (final (int position, GrayFrame earlier)
        in _beforeReference.reversed.indexed) {
      transforms[sample - 1 - position] = _enlarge(backwardChain.add(earlier));
    }
    _beforeReference.clear();
  }

  /// 축소 좌표 변환 > 영역 좌표 변환 (확대 x 변환 x 축소)
  static PlaneTransform _enlarge(PlaneTransform small) {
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
