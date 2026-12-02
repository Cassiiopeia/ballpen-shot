import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/settings_page.dart';
import '../home/home_page_test_harness.dart';

void main() {
  testWidgets('홈 > 설정: 디버그 모드 줄 없음 (개발자 도구 분석 탭으로 이동, #89)', (
    WidgetTester tester,
  ) async {
    await pumpHomePage(
      tester,
      extraOverrides: [
        appVersionProvider.overrideWith((Ref ref) => '0.7.1 (18)'),
        appPreferenceStoreProvider.overrideWithValue(
          MemoryAppPreferenceStore(),
        ),
      ],
    );
    await tester.tap(find.bySemanticsLabel('설정'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('의견 보내기'), findsOneWidget);
    expect(find.text('디버그 모드'), findsNothing);
  });
}
