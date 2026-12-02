/// 궤적 페이드 아웃: 마지막 점(착지) 이후 유지 > 사라짐 (편집 화면 그리기와 영상 내보내기 구간 계산이 같이 씀)
abstract final class TrajectoryFadeOut {
  // 착지 후 그대로 유지하는 시간, 그 뒤 사라지는 시간
  static const Duration holdDuration = Duration(milliseconds: 1000);
  static const Duration fadeDuration = Duration(milliseconds: 500);

  // 마지막 점 이후 완전히 사라질 때까지 = 유지 + 사라짐 (내보내기 끝 시각 계산용, 테스트로 고정)
  static const Duration duration = Duration(milliseconds: 1500);
}
