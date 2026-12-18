/// iOS 직전 실행 진단 읽기 (#224, 정식 빌드의 크래시 보고 #491 도 씀): 수집 시작 + 진단 읽기 (실패는 null)
abstract interface class IosExitDiagnosticsReader {
  /// 생명주기 기록·MetricKit 구독 시작 (앱 실행당 한 번)
  Future<void> start();

  /// 직전 실행 진단 채널 응답 (마지막 생명주기 상태, 분석 중 표식, 크래시 진단, 앱 종료 지표 누적)
  Future<Map<Object?, Object?>?> read();
}
