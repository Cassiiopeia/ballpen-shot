import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';

/// 보관함 목록 규칙: 정렬, 거르기, 숨기기, 날짜 묶음, 날짜 머리글·샷 이름 문구
class ShotLibraryService {
  const ShotLibraryService();

  // DateTime.weekday(1 월요일 .. 7 일요일) 순서
  static const List<String> _weekdayNames = <String>[
    '월',
    '화',
    '수',
    '목',
    '금',
    '토',
    '일',
  ];
  // 12시간제 기준 시각 (12시부터 오후)
  static const int _noonHour = 12;

  /// 만든 시각이 늦은 샷부터
  List<Shot> sortNewestFirst(List<Shot> shots) {
    return List<Shot>.of(shots)..sort(
      (Shot first, Shot second) => second.createdAt.compareTo(first.createdAt),
    );
  }

  List<Shot> filterShots(List<Shot> shots, ShotFilter filter) {
    return switch (filter) {
      ShotFilter.all => shots,
      ShotFilter.favorites => <Shot>[
        for (final Shot shot in shots)
          if (shot.isFavorite) shot,
      ],
    };
  }

  /// 삭제 대기 중인 샷 빼기 (순서 유지)
  List<Shot> excludeShots(List<Shot> shots, Set<String> hiddenShotIds) {
    if (hiddenShotIds.isEmpty) return shots;
    return <Shot>[
      for (final Shot shot in shots)
        if (!hiddenShotIds.contains(shot.id)) shot,
    ];
  }

  /// 만든 날(현지 날짜)이 같은 샷끼리 묶음 (입력 순서 유지)
  List<ShotDateGroup> groupByDate(List<Shot> shots) {
    final Map<DateTime, List<Shot>> shotsByDate = <DateTime, List<Shot>>{};
    for (final Shot shot in shots) {
      final DateTime localCreatedAt = shot.createdAt.toLocal();
      final DateTime date = DateTime(
        localCreatedAt.year,
        localCreatedAt.month,
        localCreatedAt.day,
      );
      shotsByDate.putIfAbsent(date, () => <Shot>[]).add(shot);
    }
    return <ShotDateGroup>[
      for (final MapEntry<DateTime, List<Shot>> entry in shotsByDate.entries)
        ShotDateGroup(date: entry.key, shots: entry.value),
    ];
  }

  /// 날짜 > "12월 2일 (수)"
  String formatDateHeader(DateTime date) {
    return '${date.month}월 ${date.day}일 (${_weekdayNames[date.weekday - 1]})';
  }

  /// 만든 시각 > 샷 이름 "오후 3:21 샷" (분석 목록)
  String formatShotTitle(DateTime createdAt) =>
      '${formatTimeOfDay(createdAt)} 샷';

  /// 샷 이름: 같은 날 같은 분에 만든 샷이 여러 개면 만든 순서 번호를 붙임 "오후 3:21 샷 2" (분석 목록)
  String formatDistinctShotTitle(Shot shot, List<Shot> allShots) {
    final String title = formatShotTitle(shot.createdAt);
    final List<Shot> sameTitleShots =
        allShots
            .where(
              (Shot other) =>
                  formatShotTitle(other.createdAt) == title &&
                  formatDateTime(other.createdAt) ==
                      formatDateTime(shot.createdAt),
            )
            .toList()
          ..sort((Shot a, Shot b) => a.createdAt.compareTo(b.createdAt));
    if (sameTitleShots.length < 2) return title;
    return '$title ${sameTitleShots.indexWhere((Shot other) => other.id == shot.id) + 1}';
  }

  /// 시각 > "오후 3:21"
  String formatTimeOfDay(DateTime dateTime) {
    final bool isAfternoon = dateTime.hour >= _noonHour;
    final int twelveHour = dateTime.hour % _noonHour == 0
        ? _noonHour
        : dateTime.hour % _noonHour;
    final String minute = dateTime.minute.toString().padLeft(2, '0');
    return '${isAfternoon ? '오후' : '오전'} $twelveHour:$minute';
  }

  /// 날짜·시각 > "2026년 12월 2일 (수) 오후 3:21" (기기 시간대 기준)
  String formatDateTime(DateTime dateTime) {
    final DateTime localDateTime = dateTime.toLocal();
    return '${localDateTime.year}년 ${formatDateHeader(localDateTime)}'
        ' ${formatTimeOfDay(localDateTime)}';
  }
}
