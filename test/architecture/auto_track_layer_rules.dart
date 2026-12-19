import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';
import '../support/table_test_runner.dart';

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

// 계층 규칙: 영상 플러그인은 자동 감지 data(읽기)와 편집 data(영상 저장 합성), 현장 피드백 data(영상 메타 읽기) 안에서만 씀
final RegExp _proVideoEditorImport = RegExp(
  r"""import\s+['"]package:pro_video_editor""",
);
const List<String> _proVideoEditorAllowedPaths = <String>[
  'lib/features/auto_track/data/',
  'lib/features/editor/data/',
  'lib/features/field_feedback/data/',
];

// 계층 규칙: 화면은 자동 감지 data(프레임·오디오 소스)를 직접 모름
final RegExp _autoTrackDataImport = RegExp(
  r"""import\s+['"][^'"]*features/auto_track/data/""",
);

// 예외 1건: C 계산 선언 (#509). isolate 안 domain 계산이 바로 불러야 하고, 입출력 없는 계산만 선언
const String _nativeKernelFile = 'align_kernels_native.dart';

/// 자동 감지 계층 규칙 행
TestRows readAutoTrackLayerRules() {
  final List<File> featureFiles = listDartFiles('lib/features');
  return <String, void Function()>{
    'auto_track/domain은 dart:math·dart:typed_data와 같은 폴더 파일만 import': () {
      final List<File> domainFiles = listDartFiles(_autoTrackDomainPath);
      expect(domainFiles, isNotEmpty);
      final List<String> violations = <String>[
        for (final File file in domainFiles)
          for (final RegExpMatch importMatch in _importLine.allMatches(
            readCodeWithoutComments(file),
          ))
            if (!(file.path.endsWith(_nativeKernelFile) &&
                    importMatch.group(1) == 'dart:ffi') &&
                !_autoTrackDomainAllowedLibraries.contains(
                  importMatch.group(1),
                ) &&
                (importMatch.group(1)!.contains(':') ||
                    importMatch.group(1)!.contains('/')))
              '${toProjectPath(file)}: ${importMatch.group(1)}',
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    'pro_video_editor는 auto_track/data·editor/data·field_feedback/data 밖에서 import하지 않음':
        () {
          final List<String> violations = <String>[
            for (final File file in listDartFiles('lib'))
              if (!_proVideoEditorAllowedPaths.any(
                    toProjectPath(file).startsWith,
                  ) &&
                  _proVideoEditorImport.hasMatch(readCodeWithoutComments(file)))
                toProjectPath(file),
          ];
          expect(violations, isEmpty, reason: violations.join('\n'));
        },
    'features/*/presentation은 auto_track/data를 import하지 않음': () {
      final List<String> violations = <String>[
        for (final File file in featureFiles)
          if (toProjectPath(file).contains('/presentation/') &&
              _autoTrackDataImport.hasMatch(readCodeWithoutComments(file)))
            toProjectPath(file),
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
    '자동 감지 계층 규칙 패턴이 위반 예시를 잡음': () {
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
    },
  };
}
