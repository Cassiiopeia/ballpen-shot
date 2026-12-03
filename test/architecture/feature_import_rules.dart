import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';
import '../support/table_test_runner.dart';

// 계층 규칙: domain은 화면·상태·영상 패키지를 모름
final List<RegExp> _domainForbiddenImports = <RegExp>[
  RegExp(r'''import\s+['"]package:flutter/material\.dart'''),
  RegExp(r'''import\s+['"]package:flutter/widgets\.dart'''),
  RegExp(r'''import\s+['"]package:(flutter_)?riverpod'''),
  RegExp(r'''import\s+['"]package:video_player'''),
  RegExp(r'''import\s+['"]dart:io'''),
  RegExp(r'''import\s+['"]package:path_provider'''),
  RegExp(r'''import\s+['"]package:fc_native_video_thumbnail'''),
];

// 계층 규칙: 화면은 저장소·저장 플러그인을 직접 모름 (application의 Notifier를 거침)
final List<RegExp> _presentationForbiddenImports = <RegExp>[
  RegExp(r'''import\s+['"][^'"]*_repository\.dart'''),
  RegExp(r'''import\s+['"][^'"]*shot_index_file\.dart'''),
  RegExp(r'''import\s+['"][^'"]*shot_thumbnail_extractor\.dart'''),
  RegExp(r'''import\s+['"]package:path_provider'''),
  RegExp(r'''import\s+['"]package:fc_native_video_thumbnail'''),
];

// 계층 규칙: 보관함은 자기를 쓰는 기능(편집기, 홈)을 모름
final RegExp _libraryForbiddenFeatureImport = RegExp(
  r'''import\s+['"][^'"]*features/(editor|home)/''',
);

// 계층 규칙: 파일 저장소 구현은 보관함 application 안에서만 조립
final RegExp _fileShotRepositoryImport = RegExp(
  r'''import\s+['"][^'"]*(file_shot_repository|shot_index_file|native_shot_thumbnail_extractor)\.dart''',
);
const String _libraryApplicationPath = 'lib/features/library/application/';

// 계층 규칙: 디자인 시스템은 features를 모름
final RegExp _featureImport = RegExp(r'''import\s+['"][^'"]*features/''');

/// features·디자인 시스템 import 방향 규칙 행
TestRows readFeatureImportRules() {
  final List<File> featureFiles = listDartFiles('lib/features');
  return <String, void Function()>{
    'lib/features 소스 파일을 찾음': () {
      expect(featureFiles, isNotEmpty);
    },
    'features/*/domain은 화면·상태·영상 패키지를 import하지 않음': () {
      final List<String> violations = <String>[];
      for (final File file in featureFiles) {
        final String projectPath = toProjectPath(file);
        if (!projectPath.contains('/domain/')) continue;
        final String code = readCodeWithoutComments(file);
        for (final RegExp forbiddenImport in _domainForbiddenImports) {
          if (forbiddenImport.hasMatch(code)) {
            violations.add('$projectPath: ${forbiddenImport.pattern}');
          }
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    'features/*/presentation은 저장소·저장 플러그인을 import하지 않음': () {
      final List<String> violations = <String>[];
      for (final File file in featureFiles) {
        final String projectPath = toProjectPath(file);
        if (!projectPath.contains('/presentation/')) continue;
        final String code = readCodeWithoutComments(file);
        for (final RegExp forbiddenImport in _presentationForbiddenImports) {
          if (forbiddenImport.hasMatch(code)) {
            violations.add('$projectPath: ${forbiddenImport.pattern}');
          }
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    'features/library는 editor·home을 import하지 않음': () {
      final List<File> libraryFiles = listDartFiles('lib/features/library');
      expect(libraryFiles, isNotEmpty);
      final List<String> violations = <String>[
        for (final File file in libraryFiles)
          if (_libraryForbiddenFeatureImport.hasMatch(
            readCodeWithoutComments(file),
          ))
            toProjectPath(file),
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    '파일 저장소 구현은 library/application 밖에서 import하지 않음': () {
      final List<String> violations = <String>[
        for (final File file in listDartFiles('lib'))
          if (!toProjectPath(file).startsWith(_libraryApplicationPath) &&
              _fileShotRepositoryImport.hasMatch(readCodeWithoutComments(file)))
            toProjectPath(file),
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    '계층 규칙 패턴이 위반 예시를 잡음': () {
      const String repositoryImport =
          "import 'package:ballpen_shot/features/library/application/file_shot_repository.dart';";
      expect(
        _presentationForbiddenImports.any(
          (RegExp forbiddenImport) =>
              forbiddenImport.hasMatch(repositoryImport),
        ),
        isTrue,
      );
      expect(_fileShotRepositoryImport.hasMatch(repositoryImport), isTrue);
      expect(
        _libraryForbiddenFeatureImport.hasMatch(
          "import 'package:ballpen_shot/features/editor/application/editor_state.dart';",
        ),
        isTrue,
      );
      expect(
        _domainForbiddenImports.any(
          (RegExp forbiddenImport) =>
              forbiddenImport.hasMatch("import 'dart:io';"),
        ),
        isTrue,
      );
      expect(
        _presentationForbiddenImports.any(
          (RegExp forbiddenImport) => forbiddenImport.hasMatch(
            "import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';",
          ),
        ),
        isFalse,
      );
    },
    'presentation/design은 features를 import하지 않음': () {
      final List<File> designFiles = listDartFiles('lib/presentation/design');
      expect(designFiles, isNotEmpty);
      final List<String> violations = <String>[
        for (final File file in designFiles)
          if (_featureImport.hasMatch(readCodeWithoutComments(file)))
            toProjectPath(file),
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
  };
}
