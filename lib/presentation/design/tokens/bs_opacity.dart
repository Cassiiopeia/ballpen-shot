/// 불투명도 토큰: 눈에 띄는 정도를 낮출 때의 배율
abstract final class BsOpacity {
  // 선택하지 않은 타구 궤적 (선택한 타구가 있을 때)
  static const double dimmedFlight = 0.35;
  // 궤적 가상 구간: 공이 안 보여 추정으로 이은 부분 (#177, 같은 선 색을 옅게)
  static const double virtualFlightSpan = 0.35;
}
