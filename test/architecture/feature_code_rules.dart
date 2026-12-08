import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';
import '../support/table_test_runner.dart';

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
    '뒤 흐림 직접 구현 BackdropFilter( (유리 판은 BsGlassPanel)',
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

// 공통 컴포넌트 우회: 진행 원은 BsProgressSpinner 한 곳에서만 만든다
final RegExp _rawSpinnerPattern = RegExp(r'CircularProgressIndicator\(');
const Set<String> _rawSpinnerAllowedPaths = <String>{
  'lib/presentation/design/components/bs_progress_spinner.dart',
};

/// 규칙 파일(docs/architecture/rules)의 pattern 값
RegExp _readRulePattern(String ruleId) {
  const String patternKey = 'pattern=';
  final String patternLine = File('docs/architecture/rules/$ruleId.rule')
      .readAsLinesSync()
      .firstWhere((String line) => line.startsWith(patternKey));
  return RegExp(patternLine.substring(patternKey.length), multiLine: true);
}

/// 화면 코드 직접 사용 금지 규칙 행
TestRows readFeatureCodeRules() {
  final List<File> featureFiles = listDartFiles('lib/features');
  final List<File> libraryFiles = listDartFiles('lib');
  return <String, void Function()>{
    '시스템 모달 규칙(.rule)이 직접 호출을 잡고 공통 부품은 통과시킴': () {
      final RegExp systemModal = _readRulePattern('no-system-modal');
      const List<String> violatingSnippets = <String>[
        'showDialog<bool>(context: context)',
        'showAdaptiveDialog(context: context)',
        'showCupertinoModalPopup<void>(context: context)',
        'showModalBottomSheet(context: context)',
        'showDatePicker(context: context)',
        'AlertDialog.adaptive(title: title)',
        'ScaffoldMessenger.of(context).showSnackBar(bar)',
        'PopupMenuButton<int>(itemBuilder: builder)',
      ];
      for (final String snippet in violatingSnippets) {
        expect(systemModal.hasMatch(snippet), isTrue, reason: snippet);
      }
      const List<String> allowedSnippets = <String>[
        'showBsConfirmDialog(context: context)',
        'showBsBottomSheet<void>(context: context)',
        'BsConfirmDialog(title: title)',
      ];
      for (final String snippet in allowedSnippets) {
        expect(systemModal.hasMatch(snippet), isFalse, reason: snippet);
      }
    },
    '금지 패턴이 위반 예시를 잡고 토큰 사용은 통과시킴': () {
      const List<String> violatingSnippets = <String>[
        'Color(0xff000000)',
        'Colors.white',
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
            (_ForbiddenPattern forbidden) =>
                forbidden.pattern.hasMatch(snippet),
          ),
          isTrue,
          reason: snippet,
        );
      }
      const List<String> allowedSnippets = <String>[
        'BsColors.accent',
        'EdgeInsets.all(BsSpacing.md)',
        'EdgeInsets.only(bottom: BsSpacing.md), child: Flexible(flex: 6)',
        'BorderRadius.circular(BsRadius.md)',
        'SizedBox(width: double.infinity)',
        'SizedBox(height: BsSpacing.md)',
      ];
      for (final String snippet in allowedSnippets) {
        expect(
          _featureForbiddenPatterns.any(
            (_ForbiddenPattern forbidden) =>
                forbidden.pattern.hasMatch(snippet),
          ),
          isFalse,
          reason: snippet,
        );
      }
    },
    'features 코드는 색·간격·글자 크기를 직접 쓰지 않음': () {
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
    },
    'CircularProgressIndicator는 BsProgressSpinner 안에서만 만듦': () {
      final List<String> violations = <String>[
        for (final File file in libraryFiles)
          if (!_rawSpinnerAllowedPaths.contains(toProjectPath(file)) &&
              _rawSpinnerPattern.hasMatch(readCodeWithoutComments(file)))
            toProjectPath(file),
      ];
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
  };
}
