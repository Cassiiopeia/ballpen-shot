import 'package:flutter/foundation.dart';

/// 빌드 종류: 개발자 도구 노출 판정 (컴파일 상수 2층)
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
