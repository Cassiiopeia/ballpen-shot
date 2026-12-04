import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';

/// 보관함 목록 규칙: 정렬, 거르기, 숨기기, 날짜 묶음, 날짜 머리글 문구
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
}
