/// 시간 길이 > 짧은 한국어 문구 ("42초", "1분 12초", "1시간 3분"), 1초 미만은 "0초"
abstract final class DurationLabelFormatter {
  static String format(Duration duration) {
    final int totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final int hours = totalSeconds ~/ Duration.secondsPerHour;
    final int minutes =
        totalSeconds % Duration.secondsPerHour ~/ Duration.secondsPerMinute;
    final int seconds = totalSeconds % Duration.secondsPerMinute;
    if (hours > 0) return '$hours시간 $minutes분';
    if (minutes > 0) return seconds > 0 ? '$minutes분 $seconds초' : '$minutes분';
    return '$seconds초';
  }
}
