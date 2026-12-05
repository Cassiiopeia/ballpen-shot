/// 분석 끝 자원 반환 계약 (#223): 프레임 캐시, 네이티브 디코더 세션 (구현한 소스만, 분석 결과와 무관)
/// 분석 하나가 끝날 때마다(성공·실패·취소 공통) 서비스가 한 번 부름: 다음 분석이 앞 분석 메모리 위에서 시작하지 않게
abstract interface class SwingResourceReleaser {
  Future<void> releaseAnalysisResources();
}
