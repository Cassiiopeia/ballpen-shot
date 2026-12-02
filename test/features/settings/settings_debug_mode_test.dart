import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/settings_page.dart';
import '../home/home_page_test_harness.dart';

void main() {
  testWidgets('홈 > 설정 > 디버그 모드: 누르면 켜지고 저장, 다시 누르면 꺼짐', (
    WidgetTester tester,
  ) async {
    final MemoryAppPreferenceStore store = MemoryAppPreferenceStore();
    await pumpHomePage(
      tester,
      extraOverrides: [
        appVersionProvider.overrideWith((Ref ref) => '0.7.1 (18)'),
        appPreferenceStoreProvider.overrideWithValue(store),
      ],
    );
    await tester.tap(find.bySemanticsLabel('설정'));
    await tester.pumpAndSettle();
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(container.read(isDebugModeEnabledProvider), isFalse);

    await tester.tap(find.text(SettingsPage.debugModeLabel));
    await tester.pumpAndSettle();
    expect(container.read(isDebugModeEnabledProvider), isTrue);
    expect(
      await store.readBool(DebugModeNotifier.debugModePreferenceKey),
      isTrue,
    );

    await tester.tap(find.text(SettingsPage.debugModeLabel));
    await tester.pumpAndSettle();
    expect(container.read(isDebugModeEnabledProvider), isFalse);
  });
}
