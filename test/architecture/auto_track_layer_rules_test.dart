import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// 계층 규칙: 자동 감지 domain은 순수 Dart (dart:math, dart:typed_data, 같은 폴더 파일만 허용)
final RegExp _importLine = RegExp(
  r"""^import\s+['"]([^'"]+)['"]""",
  multiLine: true,
);
const Set<String> _autoTrackDomainAllowedLibraries = <String>{
  'dart:math',
  'dart:typed_data',
};
const String _autoTrackDomainPath = 'lib/features/auto_track/domain/';

// 계층 규칙: 영상 읽기 플러그인은 자동 감지 data 안에서만 씀
final RegExp _proVideoEditorImport = RegExp(
  r"""import\s+['"]package:pro_video_editor""",
);
const String _autoTrackDataPath = 'lib/features/auto_track/data/';

// 계층 규칙: 화면은 자동 감지 data(프레임·오디오 소스)를 직접 모름
final RegExp _autoTrackDataImport = RegExp(
  r"""import\s+['"][^'"]*features/auto_track/data/""",
);

List<File> _listDartFiles(String directoryPath) {
  final Directory directory = Directory(directoryPath);
  if (!directory.existsSync()) return <File>[];
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((File file) => file.path.endsWith('.dart'))
      .toList();
}

String _toProjectPath(File file) => file.path.replaceAll(r'\', '/');

/// 주석을 뺀 소스 (주석 속 예시가 규칙에 걸리지 않게)
String _readCodeWithoutComments(File file) {
  return file
      .readAsLinesSync()
      .map((String line) => line.replaceFirst(RegExp(r'\s*//.*$'), ''))
      .join('\n');
}

void main() {
  final List<File> featureFiles = _listDartFiles('lib/features');

  test('auto_track/domain은 dart:math·dart:typed_data와 같은 폴더 파일만 import', () {
    final List<File> domainFiles = _listDartFiles(_autoTrackDomainPath);
    expect(domainFiles, isNotEmpty);
    final List<String> violations = <String>[
      for (final File file in domainFiles)
        for (final RegExpMatch importMatch in _importLine.allMatches(
          _readCodeWithoutComments(file),
        ))
          if (!_autoTrackDomainAllowedLibraries.contains(
                importMatch.group(1),
              ) &&
              (importMatch.group(1)!.contains(':') ||
                  importMatch.group(1)!.contains('/')))
            '${_toProjectPath(file)}: ${importMatch.group(1)}',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('pro_video_editor는 auto_track/data 밖에서 import하지 않음', () {
    final List<String> violations = <String>[
      for (final File file in _listDartFiles('lib'))
        if (!_toProjectPath(file).startsWith(_autoTrackDataPath) &&
            _proVideoEditorImport.hasMatch(_readCodeWithoutComments(file)))
          _toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('features/*/presentation은 auto_track/data를 import하지 않음', () {
    final List<String> violations = <String>[
      for (final File file in featureFiles)
        if (_toProjectPath(file).contains('/presentation/') &&
            _autoTrackDataImport.hasMatch(_readCodeWithoutComments(file)))
          _toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('자동 감지 계층 규칙 패턴이 위반 예시를 잡음', () {
    expect(
      _proVideoEditorImport.hasMatch(
        "import 'package:pro_video_editor/pro_video_editor.dart';",
      ),
      isTrue,
    );
    expect(
      _autoTrackDataImport.hasMatch(
        "import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';",
      ),
      isTrue,
    );
    expect(
      _importLine
          .firstMatch("import 'package:flutter/foundation.dart';")!
          .group(1),
      'package:flutter/foundation.dart',
    );
  });
}
