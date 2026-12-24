import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';

// 파일 길이 상한 (coding-conventions 3.3)
const int _maximumFileLineCount = 500;

void main() {
  test('lib 소스 파일은 500줄 이하', () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib'))
        // 번역 생성물(flutter gen-l10n)은 제외: 원본은 lib/l10n/*.arb
        if (!toProjectPath(file).startsWith('lib/l10n/') &&
            file.readAsLinesSync().length > _maximumFileLineCount)
          '${toProjectPath(file)}: ${file.readAsLinesSync().length}줄',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
