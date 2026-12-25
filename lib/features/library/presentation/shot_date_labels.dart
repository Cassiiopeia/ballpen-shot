import 'package:intl/intl.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함 날짜·시각 문구: 날짜 머리글, 샷 이름, 날짜·시각 (모양은 번역 원본의 pattern)
abstract final class ShotDateLabels {
  /// 날짜 > "12월 2일 (수)"
  static String formatDateHeader(AppLocalizations texts, DateTime date) =>
      _format(texts, texts.libraryDatePattern, date);

  /// 만든 시각 > 샷 이름 "오후 3:21 샷" (분석 목록)
  static String formatShotTitle(AppLocalizations texts, DateTime createdAt) =>
      texts.libraryShotTitle(formatTimeOfDay(texts, createdAt));

  /// 샷 이름: 같은 날 같은 분에 만든 샷이 여러 개면 만든 순서 번호를 붙임 "오후 3:21 샷 2" (분석 목록)
  static String formatDistinctShotTitle(
    AppLocalizations texts,
    Shot shot,
    List<Shot> allShots,
  ) {
    final String title = formatShotTitle(texts, shot.createdAt);
    final String dateTime = formatDateTime(texts, shot.createdAt);
    final List<Shot> sameTitleShots =
        allShots
            .where(
              (Shot other) =>
                  formatShotTitle(texts, other.createdAt) == title &&
                  formatDateTime(texts, other.createdAt) == dateTime,
            )
            .toList()
          ..sort((Shot a, Shot b) => a.createdAt.compareTo(b.createdAt));
    if (sameTitleShots.length < 2) return title;
    return '$title ${sameTitleShots.indexWhere((Shot other) => other.id == shot.id) + 1}';
  }

  /// 시각 > "오후 3:21"
  static String formatTimeOfDay(AppLocalizations texts, DateTime dateTime) =>
      _format(texts, texts.libraryTimePattern, dateTime);

  /// 날짜·시각 > "2026년 12월 2일 (수) 오후 3:21" (기기 시간대 기준)
  static String formatDateTime(AppLocalizations texts, DateTime dateTime) =>
      _format(texts, texts.libraryDateTimePattern, dateTime.toLocal());

  static String _format(
    AppLocalizations texts,
    String pattern,
    DateTime dateTime,
  ) => DateFormat(pattern, texts.localeName).format(dateTime);
}
