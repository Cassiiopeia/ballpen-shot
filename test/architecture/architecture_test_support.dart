import 'dart:io';

/// 아키텍처 규칙 테스트 공통: 소스 목록·경로·주석 제거 (단일 원본)
List<File> listDartFiles(String directoryPath) {
  final Directory directory = Directory(directoryPath);
  if (!directory.existsSync()) return <File>[];
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((File file) => file.path.endsWith('.dart'))
      .toList();
}

String toProjectPath(File file) => file.path.replaceAll(r'\', '/');

/// 주석을 뺀 소스 (주석 속 예시가 규칙에 걸리지 않게)
String readCodeWithoutComments(File file) {
  return file
      .readAsLinesSync()
      .map((String line) => line.replaceFirst(RegExp(r'\s*//.*$'), ''))
      .join('\n');
}

/// import 문의 경로 목록 (주석 제외)
final RegExp importPathPattern = RegExp(
  r"""^import\s+['"]([^'"]+)['"]""",
  multiLine: true,
);
