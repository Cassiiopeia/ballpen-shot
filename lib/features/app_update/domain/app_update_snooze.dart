/// 안내를 쉬는 기간 (필수 안내는 해당 없음)
/// "나중에" 뒤: 새 판이 또 나와도 쉼 (하루에 여러 판을 내므로 판과 묶지 않음)
const int updatePostponeQuietDays = 3;

/// 새로 설치했거나 업데이트한 직후
const int updateInstallQuietHours = 24;

/// 설치 기록: `{버전+빌드}|{처음 본 시각 ISO 8601}`
String toUpdateInstallRecord(String buildLabel, DateTime seenAt) =>
    '$buildLabel|${seenAt.toIso8601String()}';

/// 기록이 지금 판의 것이면 처음 본 시각 (다른 판·깨진 기록: null)
DateTime? readUpdateInstalledAt(String? record, String buildLabel) {
  final List<String> parts = record?.split('|') ?? const <String>[];
  if (parts.length != 2 || parts.first != buildLabel) return null;
  return DateTime.tryParse(parts.last);
}

/// "나중에"를 누른 시각(ISO 8601)과 설치 시각으로 본 쉬는 중 여부
bool isUpdateQuiet({
  required String? postponedAt,
  required DateTime installedAt,
  required DateTime now,
}) {
  final DateTime? postponed = DateTime.tryParse(postponedAt ?? '');
  return _isWithin(
        postponed,
        now,
        const Duration(days: updatePostponeQuietDays),
      ) ||
      _isWithin(
        installedAt,
        now,
        const Duration(hours: updateInstallQuietHours),
      );
}

// 기기 시계를 앞당겼다 되돌린 미래 기록은 무시 (영영 안 뜨지 않게)
bool _isWithin(DateTime? since, DateTime now, Duration period) {
  if (since == null) return false;
  final Duration elapsed = now.difference(since);
  return !elapsed.isNegative && elapsed < period;
}
