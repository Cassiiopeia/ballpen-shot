import 'dart:io';

/// 후보 조각 라벨(레포 밖) > 공/디봇/헤드 혼동표

// 조각 라벨 파일 이름. 머리 줄에 truth(정답 분류), predicted(감지 판정) 열이 있어야 함
const String _pieceLabelFileName = 'piece_labels.csv';
const String _truthColumn = 'truth';
const String _predictedColumn = 'predicted';
const String _emptySection = '라벨 없음';

/// 정답 세트 폴더 아래 조각 라벨 파일 전부 > 혼동표 md (없으면 "라벨 없음")
String buildConfusionSection(Directory fixturesDirectory) {
  // (정답, 판정) > 조각 수
  final Map<(String, String), int> countByPair = <(String, String), int>{};
  for (final File file
      in fixturesDirectory
          .listSync(recursive: true)
          .whereType<File>()
          .where((File file) => file.path.endsWith('/$_pieceLabelFileName'))) {
    final List<String> lines = file.readAsLinesSync();
    if (lines.isEmpty) continue;
    final List<String> header = lines.first.split(',');
    final int truthIndex = header.indexOf(_truthColumn);
    final int predictedIndex = header.indexOf(_predictedColumn);
    if (truthIndex < 0 || predictedIndex < 0) continue;
    for (final String line in lines.skip(1)) {
      final List<String> fields = line.split(',');
      if (fields.length <= truthIndex || fields.length <= predictedIndex) {
        continue;
      }
      final (String, String) pair = (
        fields[truthIndex].trim(),
        fields[predictedIndex].trim(),
      );
      countByPair[pair] = (countByPair[pair] ?? 0) + 1;
    }
  }
  if (countByPair.isEmpty) return _emptySection;
  final List<String> classNames = <String>{
    for (final (String truth, String predicted)
        in countByPair.keys) ...<String>[truth, predicted],
  }.toList()..sort();
  return <String>[
    '| 정답 \\ 판정 | ${classNames.join(' | ')} |',
    '|---|${'---|' * classNames.length}',
    for (final String truth in classNames)
      '| $truth | ${classNames.map((String predicted) => countByPair[(truth, predicted)] ?? 0).join(' | ')} |',
  ].join('\n');
}
