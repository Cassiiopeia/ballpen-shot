/// 재생 시각 > 큰 시간 문구 (12.88초 > "0:12.88", 소수 둘째 자리는 내림)
abstract final class PlaybackTimeFormatter {
  // 초 이하 두 자리 (1/100초)
  static const int _centisecondsPerSecond = 100;
  static const int _secondsPerMinute = 60;

  static String format(Duration time) {
    final int totalCentiseconds =
        time.inMilliseconds *
        _centisecondsPerSecond ~/
        Duration.millisecondsPerSecond;
    final int totalSeconds = totalCentiseconds ~/ _centisecondsPerSecond;
    final int centiseconds = totalCentiseconds % _centisecondsPerSecond;
    final int minutes = totalSeconds ~/ _secondsPerMinute;
    final int seconds = totalSeconds % _secondsPerMinute;
    return '$minutes:${seconds.toString().padLeft(2, '0')}'
        '.${centiseconds.toString().padLeft(2, '0')}';
  }

  /// 재생 시각 > 초 단위 문구 (12.88초 > "0:13", 반올림)
  static String formatWholeSeconds(Duration time) {
    final int totalSeconds =
        (time.inMilliseconds / Duration.millisecondsPerSecond).round();
    final int minutes = totalSeconds ~/ _secondsPerMinute;
    final int seconds = totalSeconds % _secondsPerMinute;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
