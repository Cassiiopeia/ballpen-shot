import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/table_test_runner.dart';
import 'architecture_test_support.dart';
import 'feature_code_rules.dart';
import 'trajectory_curve_rules.dart';

// 색 원본: 색 토큰·glow 토큰·소개 장면 색 토큰 세 파일만 Color(0x 리터럴을 가짐
const Set<String> _colorLiteralOwnerPaths = <String>{
  'lib/presentation/design/tokens/bs_colors.dart',
  'lib/presentation/design/tokens/bs_glow.dart',
  'lib/presentation/design/tokens/bs_scene_colors.dart',
};
final RegExp _colorLiteral = RegExp(r'(?<![A-Za-z_])Color\(0x');

void main() {
  testRows(
    '화면 코드: 색·간격·글자·대화상자·자산 직접 사용 금지, 궤적은 곡선 표본만 그림',
    <String, void Function()>{
      '색 리터럴은 토큰 파일에만 존재 (디자인 시스템 컴포넌트 포함)': () {
        final List<String> violations = <String>[
          for (final File file in listDartFiles('lib/presentation'))
            if (!_colorLiteralOwnerPaths.contains(toProjectPath(file)) &&
                _colorLiteral.hasMatch(readCodeWithoutComments(file)))
              toProjectPath(file),
        ];
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      '색 리터럴 패턴이 위반 예시를 잡음': () {
        expect(_colorLiteral.hasMatch('Color(0xff000000)'), isTrue);
        expect(_colorLiteral.hasMatch('BsColors.accent'), isFalse);
      },
      ...readFeatureCodeRules(),
      ...readTrajectoryCurveRules(),
    },
  );
}
