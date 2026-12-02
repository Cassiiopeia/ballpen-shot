import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';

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

// 예외: 궤적 프리셋 펜 색상 팔레트 원본 (프리셋은 PenColorPalette만 참조)
const Set<String> _colorLiteralAllowedPaths = <String>{
  'lib/features/trajectory/domain/pen_color_palette.dart',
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
    '대화상자 직접 사용 showDialog/AlertDialog 등 (showBsConfirmDialog 사용)',
    RegExp(
      r'(?<![A-Za-z_])show(General|Cupertino)?Dialog\(|'
      r'(?<![A-Za-z_])(Alert|Simple|CupertinoAlert)?Dialog\(',
    ),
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
  _ForbiddenPattern(
    '자산 경로 직접 사용 Image.asset/AssetImage (공통 컴포넌트를 거침)',
    RegExp(r'Image\.asset\(|AssetImage\('),
  ),
  _ForbiddenPattern('ListTile( (BsOptionTile 사용)', RegExp(r'ListTile\(')),
  _ForbiddenPattern(
    '유리 효과 직접 구현 BackdropFilter( (BsGlassSurface 사용)',
    RegExp(r'BackdropFilter\('),
  ),
  _ForbiddenPattern('그림자 직접 사용 BoxShadow(', RegExp(r'BoxShadow\(')),
  _ForbiddenPattern(
    '숫자 모서리 BorderRadius/Radius.circular(<숫자>)',
    RegExp(r'(BorderRadius|Radius)\.circular\(\s*\d'),
  ),
  _ForbiddenPattern(
    '숫자 크기 SizedBox(width/height: <숫자>)',
    RegExp(r'SizedBox\(\s*(width|height)\s*:\s*\d'),
  ),
];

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

void main() {
  final List<File> featureFiles = listDartFiles('lib/features');

  test('lib/features 소스 파일을 찾음', () {
    expect(featureFiles, isNotEmpty);
  });

  test('금지 패턴이 위반 예시를 잡고 토큰 사용은 통과시킴', () {
    const List<String> violatingSnippets = <String>[
      'Color(0xff000000)',
      'Colors.white',
      'showModalBottomSheet(context: context)',
      'showDialog(context: context)',
      'AlertDialog(title: title)',
      'showCupertinoDialog(context: context)',
      'EdgeInsets.all(13)',
      'EdgeInsets.symmetric(horizontal: BsSpacing.md, vertical: 4)',
      'EdgeInsets.only(bottom: 12)',
      'TextStyle(fontSize: 13)',
      "Image.asset('assets/logo.png')",
      'ListTile(title: text)',
      'BackdropFilter(filter: blur)',
      'BoxShadow(blurRadius: 4)',
      'BorderRadius.circular(12)',
      'SizedBox(height: 16)',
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
      'BorderRadius.circular(BsRadius.md)',
      'SizedBox(width: double.infinity)',
      'SizedBox(height: BsSpacing.md)',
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
      final String projectPath = toProjectPath(file);
      final String code = readCodeWithoutComments(file);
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
  });

  test('features/*/presentation은 저장소·저장 플러그인을 import하지 않음', () {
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
  });

  test('features/library는 editor·home을 import하지 않음', () {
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
  });

  test('파일 저장소 구현은 library/application 밖에서 import하지 않음', () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib'))
        if (!toProjectPath(file).startsWith(_libraryApplicationPath) &&
            _fileShotRepositoryImport.hasMatch(readCodeWithoutComments(file)))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('계층 규칙 패턴이 위반 예시를 잡음', () {
    const String repositoryImport =
        "import 'package:ballpen_shot/features/library/application/file_shot_repository.dart';";
    expect(
      _presentationForbiddenImports.any(
        (RegExp forbiddenImport) => forbiddenImport.hasMatch(repositoryImport),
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
  });

  test('presentation/design은 features를 import하지 않음', () {
    final List<File> designFiles = listDartFiles('lib/presentation/design');
    expect(designFiles, isNotEmpty);
    final List<String> violations = <String>[
      for (final File file in designFiles)
        if (_featureImport.hasMatch(readCodeWithoutComments(file)))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
