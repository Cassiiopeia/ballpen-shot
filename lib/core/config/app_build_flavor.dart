import 'package:flutter/foundation.dart';

/// 빌드 종류: 개발자 도구·현장 피드백 노출 판정 (컴파일 상수)
/// 테스트 빌드 = --dart-define=APP_FLAVOR=dev + APP_SHOW_DEV_TOOLS=true (.github/config/build-profile.json 의 test)
abstract final class AppBuildFlavor {
  // 테스트 빌드 표시 (dart-define, 런타임에 바꿀 수 없음)
  static const bool isTestBuild = String.fromEnvironment('APP_FLAVOR') == 'dev';

  // 개발자 도구 표시 요청 (dart-define, 'true' 일 때만)
  static const String showDevToolsDefineValue = String.fromEnvironment(
    'APP_SHOW_DEV_TOOLS',
  );

  /// 개발 도구를 쓸 수 있는 빌드: 디버그 또는 테스트 빌드
  /// 스토어 빌드는 상수 false > 이 값으로 막은 개발자 도구 코드는 빌드에서 빠짐
  static const bool canUseDevTools = kDebugMode || isTestBuild;

  /// 개발자 도구를 그릴지: 빌드 종류 + 표시 요청 두 층 모두 켜져야 함
  static const bool shouldShowDevTools =
      canUseDevTools && showDevToolsDefineValue == 'true';

  // 현장 피드백 서버 주소·토큰, 빌드 커밋 (dart-define, 테스트 빌드 워크플로가 GitHub Secret 에서 주입, 기본 빈 값)
  static const String fieldFeedbackUrl = String.fromEnvironment(
    'FIELD_FEEDBACK_URL',
  );
  static const String fieldFeedbackToken = String.fromEnvironment(
    'FIELD_FEEDBACK_TOKEN',
  );
  static const String commitSha = String.fromEnvironment('APP_COMMIT_SHA');

  /// 현장 피드백(분석 기록 실시간 전송·피드백 보내기)을 쓰는 빌드: 테스트 빌드 + 주소·토큰 모두 있음 (#184)
  /// 정식 빌드는 상수 false > 이 값으로 막은 기록·전송·버튼 코드가 빌드에서 빠짐
  static const bool canSendFieldFeedback =
      isTestBuild && fieldFeedbackUrl != '' && fieldFeedbackToken != '';

  /// 현장 피드백 판정 (시험에서 빌드 조건을 바꿔 확인): 테스트 빌드 AND 주소·토큰이 비어 있지 않음
  static bool isFieldFeedbackEnabled({
    required bool isTestBuild,
    required String serverUrl,
    required String token,
  }) => isTestBuild && serverUrl.trim().isNotEmpty && token.trim().isNotEmpty;

  /// 판정 (시험에서 빌드 조건을 바꿔 확인): 개발 도구 가능 빌드 AND 표시 요청 'true'
  static bool isDevToolsVisible({
    required bool canUseDevTools,
    required String? showDevToolsValue,
  }) => canUseDevTools && showDevToolsValue?.trim().toLowerCase() == 'true';

  /// 빌드 종류 이름: debug, test, release
  static String get buildKindName {
    if (kDebugMode) return 'debug';
    return isTestBuild ? 'test' : 'release';
  }
}
