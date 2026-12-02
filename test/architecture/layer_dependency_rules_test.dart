import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';

// 계층 규칙: 안쪽 계층(application, data, domain)은 화면(presentation)을 모름
const List<String> _innerLayerFolders = <String>[
  '/application/',
  '/data/',
  '/domain/',
];
final RegExp _presentationImport = RegExp(r'/presentation/');

// 계층 규칙: 기능 간 의존은 아래 목록의 방향만 허용 (순환 금지)
// trajectory <- auto_track / library <- analysis_queue / editor / settings <- home, dev_tools (테스트 빌드 전용, 아무도 의존하지 않음)
const Map<String, Set<String>> _allowedFeatureDependencies =
    <String, Set<String>>{
      'trajectory': <String>{},
      'auto_track': <String>{'trajectory'},
      'library': <String>{'trajectory'},
      'analysis_queue': <String>{'auto_track'},
      'editor': <String>{'auto_track', 'library', 'trajectory'},
      'settings': <String>{},
      'dev_tools': <String>{
        'analysis_queue',
        'auto_track',
        'editor',
        'home',
        'library',
        'settings',
        'trajectory',
      },
      'home': <String>{
        'analysis_queue',
        'editor',
        'library',
        'settings',
        'trajectory',
      },
    };
final RegExp _featureImportPath = RegExp(r'features/([a-z_]+)/');

// 색 원본: 색 토큰과 glow 토큰 두 파일만 Color(0x 리터럴을 가짐
const Set<String> _colorLiteralOwnerPaths = <String>{
  'lib/presentation/design/tokens/bs_colors.dart',
  'lib/presentation/design/tokens/bs_glow.dart',
};
final RegExp _colorLiteral = RegExp(r'(?<![A-Za-z_])Color\(0x');

List<String> _readImports(File file) => importPathPattern
    .allMatches(readCodeWithoutComments(file))
    .map((RegExpMatch match) => match.group(1)!)
    .toList();

void main() {
  test('application·data·domain은 presentation을 import하지 않음', () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib/features'))
        if (_innerLayerFolders.any(toProjectPath(file).contains))
          for (final String importPath in _readImports(file))
            if (_presentationImport.hasMatch(importPath))
              '${toProjectPath(file)}: $importPath',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('기능 간 import는 허용된 방향만 사용', () {
    final List<String> violations = <String>[];
    for (final File file in listDartFiles('lib/features')) {
      final String ownFeature = toProjectPath(file).split('/')[2];
      final Set<String>? allowed = _allowedFeatureDependencies[ownFeature];
      if (allowed == null) {
        violations.add('${toProjectPath(file)}: 목록에 없는 기능 $ownFeature');
        continue;
      }
      for (final String importPath in _readImports(file)) {
        final String? importedFeature = _featureImportPath
            .firstMatch(importPath)
            ?.group(1);
        if (importedFeature != null &&
            importedFeature != ownFeature &&
            !allowed.contains(importedFeature)) {
          violations.add('${toProjectPath(file)}: $importPath');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('core·presentation은 features를 import하지 않음', () {
    final List<String> violations = <String>[
      for (final File file in <File>[
        ...listDartFiles('lib/core'),
        ...listDartFiles('lib/presentation'),
      ])
        for (final String importPath in _readImports(file))
          if (_featureImportPath.hasMatch(importPath))
            '${toProjectPath(file)}: $importPath',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('색 리터럴은 토큰 파일에만 존재 (디자인 시스템 컴포넌트 포함)', () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib/presentation'))
        if (!_colorLiteralOwnerPaths.contains(toProjectPath(file)) &&
            _colorLiteral.hasMatch(readCodeWithoutComments(file)))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('규칙 패턴이 위반 예시를 잡음', () {
    expect(_colorLiteral.hasMatch('Color(0xff000000)'), isTrue);
    expect(_colorLiteral.hasMatch('BsColors.accent'), isFalse);
    expect(
      _featureImportPath
          .firstMatch("import 'package:ballpen_shot/features/editor/x.dart';")!
          .group(1),
      'editor',
    );
    expect(
      _presentationImport.hasMatch('features/home/presentation/a.dart'),
      isTrue,
    );
  });
}
