import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';

void main() {
  group('AppBuildFlavor.isDevToolsVisible: 노출 조건 3가지', () {
    test('디버그 빌드: 표시 요청이 있어야만 보임', () {
      expect(
        AppBuildFlavor.isDevToolsVisible(
          canUseDevTools: true,
          showDevToolsValue: null,
        ),
        isFalse,
      );
      expect(
        AppBuildFlavor.isDevToolsVisible(
          canUseDevTools: true,
          showDevToolsValue: 'true',
        ),
        isTrue,
      );
    });

    test('테스트 빌드(APP_FLAVOR=dev + 표시 요청): 보임, 표시 요청 false 면 숨김', () {
      expect(
        AppBuildFlavor.isDevToolsVisible(
          canUseDevTools: true,
          showDevToolsValue: ' TRUE ',
        ),
        isTrue,
      );
      expect(
        AppBuildFlavor.isDevToolsVisible(
          canUseDevTools: true,
          showDevToolsValue: 'false',
        ),
        isFalse,
      );
    });

    test('운영 빌드: 표시 요청 값과 무관하게 항상 숨김', () {
      expect(
        AppBuildFlavor.isDevToolsVisible(
          canUseDevTools: false,
          showDevToolsValue: 'true',
        ),
        isFalse,
      );
    });
  });

  test('시험 실행(디버그, define 없음): 도구는 쓸 수 있지만 표시 요청이 없어 숨김', () {
    expect(AppBuildFlavor.canUseDevTools, isTrue);
    expect(AppBuildFlavor.shouldShowDevTools, isFalse);
    expect(AppBuildFlavor.buildKindName, 'debug');
  });
}
