/// 로그 단계: info 일반 기록, warning 계속 진행 가능한 이상, error 실패
enum AppLogLevel { info, warning, error }

/// 로그 한 줄: 시각, 단계, 정리된 본문
class AppLogEntry {
  const AppLogEntry({
    required this.time,
    required this.level,
    required this.message,
  });

  final DateTime time;
  final AppLogLevel level;
  // "[기능 동작] 내용" 형태, 이미 정리된 값
  final String message;

  /// 표시용: HH:mm:ss.SSS + 단계 글자(I/W/E) + 본문
  String toLine() {
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final String clock =
        '${twoDigits(time.hour)}:${twoDigits(time.minute)}:${twoDigits(time.second)}'
        '.${time.millisecond.toString().padLeft(3, '0')}';
    return '$clock ${level.name[0].toUpperCase()} $message';
  }
}
