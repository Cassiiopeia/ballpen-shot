/// 로그 보기 범위: all 전체, autoTrack 자동 감지, errorOnly 오류만
enum DevLogScope {
  all('전체'),
  autoTrack('자동 감지'),
  errorOnly('오류');

  const DevLogScope(this.label);

  final String label;
}

/// 로그 줄 거르기: 범위 > 검색어(대소문자 무시) > 최신순
abstract final class DevLogFilter {
  // 자동 감지 로그 접두사: [auto track ...]
  static const String _autoTrackTagPrefix = '[auto track';
  // AppLogEntry.toLine 형식 "HH:mm:ss.SSS E [태그] 본문" 의 오류 표시
  static final RegExp _errorLinePattern = RegExp(r'^\S+ E ');

  /// 오래된 순 로그 줄 > 조건에 맞는 줄 (최신이 먼저)
  static List<String> apply({
    required List<String> oldestFirstLines,
    required DevLogScope scope,
    String searchText = '',
  }) {
    final String normalizedSearch = searchText.trim().toLowerCase();
    return <String>[
      for (final String line in oldestFirstLines.reversed)
        if (_isInScope(line, scope) &&
            (normalizedSearch.isEmpty ||
                line.toLowerCase().contains(normalizedSearch)))
          line,
    ];
  }

  static bool _isInScope(String line, DevLogScope scope) => switch (scope) {
    DevLogScope.all => true,
    DevLogScope.autoTrack => line.contains(_autoTrackTagPrefix),
    DevLogScope.errorOnly => _errorLinePattern.hasMatch(line),
  };
}
