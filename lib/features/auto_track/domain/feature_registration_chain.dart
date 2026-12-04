import 'feature_frame_aligner.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';
import 'similarity_ransac_fitter.dart';

/// 정합에 쓰는 출발 프레임과 그 프레임의 변환 (기준 > 그 프레임)
typedef _PlacedFrame = ({
  FeatureAlignmentFrame frame,
  PlaneTransform transform,
});

/// 기준에서 한 방향(앞 또는 뒤)으로 이어지는 프레임 정합 (원본: flightlib camera_transforms 한 사슬, 축소 좌표)
/// 프레임마다 기준 직접 정합 > 실패 시 키프레임 직접 정합 > 모두 실패면 직전 변환 유지
/// 직전 결과는 초기값으로만 쓰고 누적하지 않음, 키프레임은 기준에 직접 맞았거나 겹침이 줄어든 프레임
class FeatureRegistrationChain {
  FeatureRegistrationChain(this.reference)
    : _keyframe = (frame: reference, transform: PlaneTransform.identity),
      _lastReliable = (frame: reference, transform: PlaneTransform.identity);

  // 키프레임 정합 인라이어가 이보다 적으면 현재 프레임을 새 키프레임으로 (flightlib 값)
  static const int keyframeRenewInlierCount = 80;
  // 직전 대비 비현실적 변화 (축소 px 이동, 배율 비율) = 오정합으로 버림
  static const double maximumStepShiftPixels = 24;
  static const double maximumStepScaleChange = 0.15;
  // 초기값 후보: 직전 변환에 더하는 화면 중심 확대 배율 (폰 디지털 줌 급변 대응)
  static const List<double> zoomGuesses = <double>[1.1, 1.2, 0.9, 1.35, 0.8];

  final FeatureAlignmentFrame reference;
  PlaneTransform _previous = PlaneTransform.identity;
  PlaneTransform? _beforePrevious;
  bool _isPreviousReliable = true;
  _PlacedFrame _keyframe;
  _PlacedFrame _lastReliable;

  /// 다음 프레임 (축소 회색) > 기준 > 그 프레임 변환 (축소 좌표)
  PlaneTransform add(GrayFrame target) {
    final List<PlaneTransform> guesses = _initialGuesses(target);
    bool isDirect = true;
    SimilarityFit? placed = _registerAny(
      (frame: reference, transform: PlaneTransform.identity),
      target,
      guesses,
    );
    if (placed == null) {
      isDirect = false;
      placed = _registerWithKeyframe(target, guesses);
    }
    if (placed == null) {
      // 흐림·가림·급줌: 직전 변환 유지, 키프레임으로 쓰지 않음
      _isPreviousReliable = false;
      _beforePrevious = null;
      return _previous;
    }
    final _PlacedFrame current = (
      frame: FeatureAlignmentFrame(target),
      transform: placed.transform,
    );
    _isPreviousReliable = true;
    _lastReliable = current;
    if (isDirect || placed.inlierCount < keyframeRenewInlierCount) {
      _keyframe = current;
    }
    _beforePrevious = _previous;
    return _previous = placed.transform;
  }

  /// 키프레임 직접 정합 (실패하면 마지막 신뢰 프레임을 새 키프레임으로 한 번 더)
  SimilarityFit? _registerWithKeyframe(
    GrayFrame target,
    List<PlaneTransform> guesses,
  ) {
    if (!identical(_keyframe.frame, reference)) {
      final SimilarityFit? placed = _registerAny(_keyframe, target, guesses);
      if (placed != null || identical(_lastReliable.frame, _keyframe.frame)) {
        return placed;
      }
    } else if (identical(_lastReliable.frame, reference)) {
      return null;
    }
    _keyframe = _lastReliable;
    return _registerAny(_keyframe, target, guesses);
  }

  /// 초기값 후보 차례로 > 첫 성공 (기준 > 대상 변환, 인라이어 수), 직전이 신뢰면 변화가 현실적인 것만
  SimilarityFit? _registerAny(
    _PlacedFrame source,
    GrayFrame target,
    List<PlaneTransform> guesses,
  ) {
    final PlaneTransform sourceInverse = source.transform.inverted;
    for (final PlaneTransform guess in guesses) {
      final SimilarityFit? step = FeatureFrameAligner.alignWithInitial(
        source.frame,
        target,
        guess.after(sourceInverse),
      );
      if (step == null) continue;
      final PlaneTransform current = step.transform.after(source.transform);
      if (!_isPreviousReliable || _isPlausibleStep(current)) {
        return (transform: current, inlierCount: step.inlierCount);
      }
    }
    return null;
  }

  bool _isPlausibleStep(PlaneTransform current) {
    final List<double> step = current.after(_previous.inverted).matrix;
    final double shift = step[2].abs() > step[5].abs()
        ? step[2].abs()
        : step[5].abs();
    return shift <= maximumStepShiftPixels &&
        (PlaneTransform(step).scale - 1).abs() <= maximumStepScaleChange;
  }

  /// 등속 예측 > 직전 변환 > 화면 중심 줌 변형
  List<PlaneTransform> _initialGuesses(GrayFrame target) {
    final PlaneTransform? beforePrevious = _beforePrevious;
    return <PlaneTransform>[
      if (beforePrevious != null)
        _previous.after(beforePrevious.inverted).after(_previous),
      _previous,
      for (final double zoom in zoomGuesses)
        PlaneTransform.zoomAbout(
          zoom,
          target.width / 2,
          target.height / 2,
        ).after(_previous),
    ];
  }
}
