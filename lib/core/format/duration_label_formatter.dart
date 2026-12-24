import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 시간 길이 > 짧은 문구 ("42초", "1분 12초", "1시간 3분"), 1초 미만은 "0초"
abstract final class DurationLabelFormatter {
  static String format(AppLocalizations texts, Duration duration) {
    final int totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final int hours = totalSeconds ~/ Duration.secondsPerHour;
    final int minutes =
        totalSeconds % Duration.secondsPerHour ~/ Duration.secondsPerMinute;
    final int seconds = totalSeconds % Duration.secondsPerMinute;
    if (hours > 0) return texts.durationHoursMinutes(hours, minutes);
    if (minutes == 0) return texts.durationSeconds(seconds);
    return seconds > 0
        ? texts.durationMinutesSeconds(minutes, seconds)
        : texts.durationMinutes(minutes);
  }
}
