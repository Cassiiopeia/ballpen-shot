/// 진단 정보: 앱 버전, 기기·OS, (직전 크래시), (끊긴 분석), 최근 분석 요약, 최근 로그
/// 영상 내용·계정은 없음, 영상 파일 이름은 분석 요약에 포함
class DiagnosticReport {
  const DiagnosticReport({
    required this.appVersion,
    required this.deviceDescription,
    required this.analysisSummaries,
    required this.logLines,
    this.previousCrashText,
    this.interruptedAnalysisText,
  });

  // "0.7.1 (18)" 형태
  final String appVersion;
  // "ios Version 18.1 ..." 형태
  final String deviceDescription;
  // 분석 한 건당 여러 줄 묶음 (오래된 순)
  final List<String> analysisSummaries;
  final List<String> logLines;
  // 크래시 보고에서 보내기를 고른 때만 있음: 직전 종료 사유·스택·직전 로그 글
  final String? previousCrashText;
  // 분석이 끊긴 적이 있을 때만: 마지막 진행 상태·앱 종료 횟수
  final String? interruptedAnalysisText;

  /// 메일 본문·복사용 텍스트: 항목별 머리글 + 내용
  String toText() {
    final StringBuffer text = StringBuffer()
      ..writeln('[app] $appVersion')
      ..writeln('[device] $deviceDescription')
      ..writeln();
    if (previousCrashText != null) {
      text
        ..writeln(previousCrashText)
        ..writeln();
    }
    if (interruptedAnalysisText != null) {
      text
        ..writeln(interruptedAnalysisText)
        ..writeln();
    }
    text.writeln('[recent analyses : ${analysisSummaries.length}]');
    if (analysisSummaries.isEmpty) text.writeln('(none)');
    for (final String summary in analysisSummaries) {
      text
        ..writeln(summary)
        ..writeln();
    }
    text.writeln('[recent logs : ${logLines.length}]');
    if (logLines.isEmpty) text.writeln('(none)');
    for (final String line in logLines) {
      text.writeln(line);
    }
    return text.toString().trimRight();
  }
}
