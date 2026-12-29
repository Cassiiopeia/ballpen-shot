import 'app_version.dart';

/// 안내에 쓰는 이유 줄 수 상한
const int maximumReleaseReasonCount = 2;

// 스토어 새 소식의 항목 머리표
const String _storeBullet = '•';

/// App Store 새 소식 글 > 앞 항목의 첫 문장 (항목 머리표가 없으면 빈 목록)
List<String> reasonsFromStoreNotes(String storeNotes) => _toReasons(<String>[
  for (final String line in storeNotes.split('\n'))
    if (line.trim().startsWith(_storeBullet)) line.trim().substring(1),
]);

/// CHANGELOG.json > 설치한 판 바로 다음 판의 항목 (어느 판을 받든 그 판의 내용은 들어 있음)
/// releases[].parsed_changes.{분류}.items 구조, 다르면 빈 목록
List<String> reasonsFromChangelog(Object? changelog, String installedVersion) {
  final Object? releases = changelog is Map ? changelog['releases'] : null;
  if (releases is! List) return const <String>[];
  Map<Object?, Object?>? next;
  String nextVersion = '';
  for (final Object? release in releases) {
    final Object? version = release is Map ? release['version'] : null;
    if (release is! Map || version is! String) continue;
    if (!isVersionLower(installedVersion, version)) continue;
    if (next == null || isVersionLower(version, nextVersion)) {
      next = release;
      nextVersion = version;
    }
  }
  final Object? changes = next?['parsed_changes'];
  if (changes is! Map) return const <String>[];
  return _toReasons(<String>[
    for (final Object? category in changes.values)
      if (category is Map && category['items'] is List)
        ...(category['items'] as List<Object?>).whereType<String>(),
  ]);
}

/// 항목 > 첫 문장, 빈 줄 제외, 상한까지
List<String> _toReasons(List<String> items) => items
    .map((String item) => item.split('. ').first.trim())
    .where((String item) => item.isNotEmpty)
    .take(maximumReleaseReasonCount)
    .toList(growable: false);
