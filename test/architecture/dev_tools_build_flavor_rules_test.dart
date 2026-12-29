import 'dart:io';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/table_test_runner.dart';
import 'architecture_test_support.dart';

// 개발자 도구 코드(lib/features/dev_tools/)를 import 해도 되는 바깥 파일 (이유 포함)
// 각 파일은 AppBuildFlavor.canUseDevTools 상수 판정 안에서만 참조해야 함 (스토어 빌드에서 코드가 빠지게)
const Set<String> _devToolsImportAllowedPaths = <String>{
  // MaterialApp.builder 에서 가장자리 손잡이 덮개를 한 번 감쌈
  'lib/app/ballpen_shot_app.dart',
  // 저장소·분석 서비스에 상황 흉내 덮개를 씌우는 provider 교체 (앱 조립 지점)
  'lib/main.dart',
};

// AppBuildFlavor 를 직접 읽어도 되는 바깥 파일 (이유 포함)
const Set<String> _buildFlavorReadAllowedPaths = <String>{
  // 개발 도구를 쓸 수 없는 빌드에서는 저장된 디버그 모드 값을 무시
  'lib/core/preferences/debug_mode_notifier.dart',
  // 스토어 빌드만 실제 광고 ID, 테스트 빌드는 시험 ID (#662)
  'lib/core/config/ad_unit_ids.dart',
  // 테스트 빌드에서는 스토어 새 판 확인을 하지 않음 (#1045)
  'lib/features/app_update/application/app_update_providers.dart',
  // 공개 전 간단한 편집은 시험 빌드에서만 (#1056)
  'lib/core/entitlement/feature_access.dart',
};

// 현장 피드백 코드(lib/features/field_feedback/)를 import 해도 되는 바깥 파일 (이유 포함, #184)
// 각 파일은 AppBuildFlavor.canSendFieldFeedback 상수 판정 안에서만 참조해야 함 (정식 빌드에서 기록·전송·버튼 코드가 빠지게)
const Set<String> _fieldFeedbackImportAllowedPaths = <String>{
  // 분석 계측 연결·전송기 조립 (앱 조립 지점)
  'lib/main.dart',
  // 편집 화면 위 줄의 피드백 보내기 버튼
  'lib/features/editor/presentation/pages/editor_page.dart',
};
const String _fieldFeedbackFolder = 'lib/features/field_feedback/';
const String _fieldFeedbackGuardExpression =
    'AppBuildFlavor.canSendFieldFeedback';
final RegExp _fieldFeedbackImport = RegExp(
  r'''import\s+['"][^'"]*features/field_feedback/''',
);

const String _devToolsFolder = 'lib/features/dev_tools/';
const String _buildFlavorFile = 'lib/core/config/app_build_flavor.dart';
const String _guardExpression = 'AppBuildFlavor.canUseDevTools';

final RegExp _devToolsImport = RegExp(
  r'''import\s+['"][^'"]*features/dev_tools/''',
);

void main() {
  final List<File> sourceFiles = listDartFiles('lib');

  testRows(
    '개발자 도구·현장 피드백 노출: 허용 파일·상수 판정 안에서만, 운영 빌드는 숨김',
    <String, void Function()>{
      '개발자 도구 import 는 허용 목록 파일만, 상수 판정 안에서만': () {
        final List<String> violations = <String>[];
        for (final File file in sourceFiles) {
          final String projectPath = toProjectPath(file);
          if (projectPath.startsWith(_devToolsFolder)) continue;
          final String code = readCodeWithoutComments(file);
          if (!_devToolsImport.hasMatch(code)) continue;
          if (!_devToolsImportAllowedPaths.contains(projectPath)) {
            violations.add('$projectPath: 허용 목록 밖에서 개발자 도구를 import');
          } else if (!code.contains(_guardExpression)) {
            violations.add('$projectPath: $_guardExpression 판정 없이 개발자 도구를 씀');
          }
        }
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      '허용 목록 파일이 실제로 개발자 도구를 쓰고 있음 (안 쓰면 목록에서 뺌)': () {
        final Set<String> importingPaths = <String>{
          for (final File file in sourceFiles)
            if (_devToolsImport.hasMatch(readCodeWithoutComments(file)))
              toProjectPath(file),
        };
        for (final String allowedPath in _devToolsImportAllowedPaths) {
          expect(importingPaths, contains(allowedPath), reason: allowedPath);
        }
      },
      'AppBuildFlavor 는 도구 폴더·허용 목록 밖에서 읽지 않음': () {
        final List<String> violations = <String>[];
        for (final File file in sourceFiles) {
          final String projectPath = toProjectPath(file);
          if (projectPath.startsWith(_devToolsFolder) ||
              projectPath == _buildFlavorFile ||
              _devToolsImportAllowedPaths.contains(projectPath) ||
              _buildFlavorReadAllowedPaths.contains(projectPath) ||
              _fieldFeedbackImportAllowedPaths.contains(projectPath)) {
            continue;
          }
          if (readCodeWithoutComments(file).contains('AppBuildFlavor')) {
            violations.add(projectPath);
          }
        }
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      '현장 피드백 import 는 허용 목록 파일만, 상수 판정 안에서만 (허용 파일은 실제로 씀)': () {
        final List<String> violations = <String>[];
        final Set<String> importingPaths = <String>{};
        for (final File file in sourceFiles) {
          final String projectPath = toProjectPath(file);
          if (projectPath.startsWith(_fieldFeedbackFolder)) continue;
          final String code = readCodeWithoutComments(file);
          if (!_fieldFeedbackImport.hasMatch(code)) continue;
          importingPaths.add(projectPath);
          if (!_fieldFeedbackImportAllowedPaths.contains(projectPath)) {
            violations.add('$projectPath: 허용 목록 밖에서 현장 피드백을 import');
          } else if (!code.contains(_fieldFeedbackGuardExpression)) {
            violations.add(
              '$projectPath: $_fieldFeedbackGuardExpression 판정 없이 씀',
            );
          }
        }
        expect(violations, isEmpty, reason: violations.join('\n'));
        expect(importingPaths, _fieldFeedbackImportAllowedPaths);
      },
      '현장 피드백 판정 표: 테스트 빌드 + 주소·토큰 모두 있어야 켜짐, define 없는 실행은 꺼짐': () {
        // (테스트 빌드, 주소, 토큰, 켜짐)
        for (final (bool isTestBuild, String serverUrl, String token, bool isOn)
            in <(bool, String, String, bool)>[
              (true, 'https://example.invalid', 'token', true),
              (false, 'https://example.invalid', 'token', false),
              (true, '', 'token', false),
              (true, 'https://example.invalid', ' ', false),
            ]) {
          expect(
            AppBuildFlavor.isFieldFeedbackEnabled(
              isTestBuild: isTestBuild,
              serverUrl: serverUrl,
              token: token,
            ),
            isOn,
            reason: 'test=$isTestBuild url=$serverUrl token=$token',
          );
        }
        expect(AppBuildFlavor.canSendFieldFeedback, isFalse);
      },
      '빌드 판정 표 > 노출 여부': () {
        // (도구 사용 가능, 표시 요청 값, 노출)
        for (final (
              bool canUseDevTools,
              String? showDevToolsValue,
              bool isVisible,
            )
            in <(bool, String?, bool)>[
              (true, null, false),
              (true, 'true', true),
              (true, ' TRUE ', true),
              (true, 'false', false),
              (false, 'true', false),
            ]) {
          expect(
            AppBuildFlavor.isDevToolsVisible(
              canUseDevTools: canUseDevTools,
              showDevToolsValue: showDevToolsValue,
            ),
            isVisible,
            reason: 'canUseDevTools=$canUseDevTools value=$showDevToolsValue',
          );
        }
        // define 없는 시험 실행: 사용 가능, 노출 안 함
        expect(AppBuildFlavor.canUseDevTools, isTrue);
        expect(AppBuildFlavor.shouldShowDevTools, isFalse);
      },
    },
  );
}
