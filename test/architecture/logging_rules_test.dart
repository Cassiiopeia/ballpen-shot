import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// 로그 출력은 AppLogger 한 곳에서만 (print, debugPrint, developer.log 직접 사용 금지)
final RegExp _directOutputPattern = RegExp(
  r'(?<![A-Za-z_.])(print|debugPrint|debugPrintStack)\(|developer\.log\(',
);

// 예외: AppLogger 자신 (콘솔 출력의 유일한 출구)
const Set<String> _directOutputAllowedPaths = <String>{
  'lib/core/logging/app_logger.dart',
};

String _readCodeWithoutComments(File file) {
  return file
      .readAsLinesSync()
      .map((String line) => line.replaceFirst(RegExp(r'\s*//.*$'), ''))
      .join('\n');
}

void main() {
  test('직접 출력 패턴이 위반 예시를 잡고 AppLogger 호출은 통과시킴', () {
    for (final String snippet in <String>[
      "print('x')",
      "debugPrint('x')",
      "developer.log('x')",
    ]) {
      expect(_directOutputPattern.hasMatch(snippet), isTrue, reason: snippet);
    }
    for (final String snippet in <String>[
      "AppLogger.info('tag', 'x')",
      'blueprint(1)',
    ]) {
      expect(_directOutputPattern.hasMatch(snippet), isFalse, reason: snippet);
    }
  });

  test('lib 코드는 print·debugPrint를 직접 쓰지 않고 AppLogger를 씀', () {
    final List<File> libraryFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .toList();
    expect(libraryFiles, isNotEmpty);
    final List<String> violations = <String>[
      for (final File file in libraryFiles)
        if (!_directOutputAllowedPaths.contains(
              file.path.replaceAll(r'\', '/'),
            ) &&
            _directOutputPattern.hasMatch(_readCodeWithoutComments(file)))
          file.path,
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
