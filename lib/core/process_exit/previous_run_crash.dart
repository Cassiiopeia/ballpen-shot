import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

/// 직전 실행이 끝난 방식 3가지: crash 크래시·ANR, memoryKill 메모리 부족으로 종료됨, analysisInterrupted 앞 화면 분석 중 끊김(원인 모름)
enum PreviousRunCrashKind { crash, memoryKill, analysisInterrupted }

/// 직전 실행 크래시 기록: 종료 사유 + 크래시 스택 + 직전 실행 마지막 로그
/// 기기 안에서만 쓰고, 사용자가 보고서 보내기를 고른 때만 메일 본문에 들어감
class PreviousRunCrash {
  const PreviousRunCrash({
    required this.kind,
    required this.reasonName,
    required this.fingerprint,
    this.description,
    this.occurredAtText,
    this.crashTrace,
    this.logLines = const <String>[],
  });

  // 메일 길이 한계 때문에 본문에 넣는 스택 줄 수, 직전 로그 줄 수
  static const int maximumReportTraceLineCount = 12;
  static const int maximumReportLogLineCount = 25;

  final PreviousRunCrashKind kind;

  /// 종료 사유 이름 (crash, lowMemory, interruptedWhileAnalyzing)
  final String reasonName;

  /// 같은 종료를 두 번 묻지 않기 위한 값: 사유 + 종료 시각
  final String fingerprint;
  final String? description;
  final String? occurredAtText;
  final String? crashTrace;

  /// 직전 실행 로그 (오래된 순)
  final List<String> logLines;

  /// 메일 본문용 진단 글: 종료 사유 > 스택 앞부분 > 직전 로그 끝부분
  String toReportText() {
    final List<String> traceLines = (crashTrace ?? '')
        .split('\n')
        .where((String line) => line.trim().isNotEmpty)
        .take(maximumReportTraceLineCount)
        .toList();
    final List<String> recentLogLines =
        logLines.length <= maximumReportLogLineCount
        ? logLines
        : logLines.sublist(logLines.length - maximumReportLogLineCount);
    final StringBuffer text = StringBuffer()
      ..writeln('[previous exit]')
      ..writeln('reason: $reasonName');
    if (occurredAtText != null) text.writeln('at: $occurredAtText');
    if (description != null && description!.isNotEmpty) {
      text.writeln('description: ${LogValueSanitizer.sanitize(description)}');
    }
    if (traceLines.isNotEmpty) {
      text.writeln('[previous crash trace : ${traceLines.length}]');
      for (final String line in traceLines) {
        text.writeln(LogValueSanitizer.sanitize(line));
      }
    }
    text.writeln('[previous logs : ${recentLogLines.length}]');
    if (recentLogLines.isEmpty) text.writeln('(none)');
    for (final String line in recentLogLines) {
      text.writeln(line);
    }
    return text.toString().trimRight();
  }
}
