/// 궤적 페이드 아웃: 마지막 점(착지) 이후 유지 > 출발점부터 그려진 순서대로 지워짐 (편집 화면 그리기와 영상 내보내기 구간 계산이 같이 씀)
abstract final class TrajectoryFadeOut {
  // 착지 후 그대로 유지하는 시간, 그 뒤 출발점 > 착지점으로 지우는 최대 시간 (짧은 타구는 그 비행 시간만큼)
  static const Duration holdDuration = Duration(milliseconds: 1000);
  static const Duration fadeDuration = Duration(milliseconds: 800);

  // 마지막 점 이후 완전히 사라질 때까지 최대 = 유지 + 지우기 (내보내기 끝 시각 계산용)
  static const Duration duration = Duration(milliseconds: 1800);
}
