/// "나중에" 기록: `{새 판 표시}|{yyyy-MM-dd}` (같은 판은 기기 날짜로 하루 한 번)
String toUpdateSnoozeRecord(String versionLabel, DateTime now) {
  final String month = now.month.toString().padLeft(2, '0');
  final String day = now.day.toString().padLeft(2, '0');
  return '$versionLabel|${now.year}-$month-$day';
}

/// 오늘 그 판을 이미 보여 줬는가
bool isUpdateSnoozed(String? record, String versionLabel, DateTime now) =>
    record == toUpdateSnoozeRecord(versionLabel, now);
