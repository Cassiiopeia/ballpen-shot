import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 금지 규칙 하나: 이름, 찾을 패턴, 허용 파일 목록
class _ForbiddenPattern {
  const _ForbiddenPattern(
    this.name,
    this.pattern, {
    this.allowedPaths = const {},
  });

  final String name;
  final RegExp pattern;
  final Set<String> allowedPaths;
}

// 예외: 프리셋 고유 색 정의 (팔레트와 별개인 프리셋 원본)
const Set<String> _colorLiteralAllowedPaths = <String>{
  'lib/features/trajectory/domain/trajectory_preset.dart',
};

final List<_ForbiddenPattern> _featureForbiddenPatterns = <_ForbiddenPattern>[
  _ForbiddenPattern(
    '색 값 직접 사용 Color(0x',
    RegExp(r'(?<![A-Za-z_])Color\(0x'),
    allowedPaths: _colorLiteralAllowedPaths,
  ),
  _ForbiddenPattern('Material 색 Colors.', RegExp(r'(?<![A-Za-z_])Colors\.')),
  _ForbiddenPattern('showModalBottomSheet(', RegExp(r'showModalBottomSheet\(')),
  _ForbiddenPattern(
    'showDialog( (showBsConfirmDialog 사용)',
    RegExp(r'(?<![A-Za-z_])show(General)?Dialog\('),
  ),
  _ForbiddenPattern(
    '숫자 간격 EdgeInsets.all(<숫자>)',
    RegExp(r'EdgeInsets\.all\(\s*\d'),
  ),
  _ForbiddenPattern(
    '숫자 간격 EdgeInsets.symmetric/only/fromLTRB(<숫자>)',
    RegExp(
      r'EdgeInsets(Directional)?\.(symmetric|only|fromLTRB|fromSTEB)\('
      r'[^;()]*?(:\s*|\(\s*|,\s*)\d',
    ),
  ),
  _ForbiddenPattern('글자 크기 fontSize:', RegExp(r'fontSize\s*:')),
];

// 계층 규칙: domain은 화면·상태·영상 패키지를 모름
final List<RegExp> _domainForbiddenImports = <RegExp>[
  RegExp(r'''import\s+['"]package:flutter/material\.dart'''),
  RegExp(r'''import\s+['"]package:flutter/widgets\.dart'''),
  RegExp(r'''import\s+['"]package:(flutter_)?riverpod'''),
  RegExp(r'''import\s+['"]package:video_player'''),
];

// 계층 규칙: 디자인 시스템은 features를 모름
final RegExp _featureImport = RegExp(r'''import\s+['"][^'"]*features/''');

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

  test('lib/features 소스 파일을 찾음', () {
    expect(featureFiles, isNotEmpty);
  });

  test('금지 패턴이 위반 예시를 잡고 토큰 사용은 통과시킴', () {
    const List<String> violatingSnippets = <String>[
      'Color(0xff000000)',
      'Colors.white',
      'showModalBottomSheet(context: context)',
      'showDialog(context: context)',
      'EdgeInsets.all(13)',
      'EdgeInsets.symmetric(horizontal: BsSpacing.md, vertical: 4)',
      'EdgeInsets.only(bottom: 12)',
      'TextStyle(fontSize: 13)',
    ];
    for (final String snippet in violatingSnippets) {
      expect(
        _featureForbiddenPatterns.any(
          (_ForbiddenPattern forbidden) => forbidden.pattern.hasMatch(snippet),
        ),
        isTrue,
        reason: snippet,
      );
    }
    const List<String> allowedSnippets = <String>[
      'BsColors.accent',
      'EdgeInsets.all(BsSpacing.md)',
      'EdgeInsets.only(bottom: BsSpacing.md), child: Flexible(flex: 6)',
      'showBsConfirmDialog(context: context)',
    ];
    for (final String snippet in allowedSnippets) {
      expect(
        _featureForbiddenPatterns.any(
          (_ForbiddenPattern forbidden) => forbidden.pattern.hasMatch(snippet),
        ),
        isFalse,
        reason: snippet,
      );
    }
  });

  test('features 코드는 색·간격·글자 크기·대화상자를 직접 쓰지 않음', () {
    final List<String> violations = <String>[];
    for (final File file in featureFiles) {
      final String projectPath = _toProjectPath(file);
      final String code = _readCodeWithoutComments(file);
      for (final _ForbiddenPattern forbidden in _featureForbiddenPatterns) {
        if (forbidden.allowedPaths.contains(projectPath)) continue;
        if (forbidden.pattern.hasMatch(code)) {
          violations.add('$projectPath: ${forbidden.name}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('features/*/domain은 화면·상태·영상 패키지를 import하지 않음', () {
    final List<String> violations = <String>[];
    for (final File file in featureFiles) {
      final String projectPath = _toProjectPath(file);
      if (!projectPath.contains('/domain/')) continue;
      final String code = _readCodeWithoutComments(file);
      for (final RegExp forbiddenImport in _domainForbiddenImports) {
        if (forbiddenImport.hasMatch(code)) {
          violations.add('$projectPath: ${forbiddenImport.pattern}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('presentation/design은 features를 import하지 않음', () {
    final List<File> designFiles = _listDartFiles('lib/presentation/design');
    expect(designFiles, isNotEmpty);
    final List<String> violations = <String>[
      for (final File file in designFiles)
        if (_featureImport.hasMatch(_readCodeWithoutComments(file)))
          _toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
