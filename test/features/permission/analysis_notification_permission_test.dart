import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';
import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_notification_prompt_sheet.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/permission_settings_section.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

import '../../support/fake_permission.dart';
import '../home/fake_analysis_continuation_platform.dart';

void main() {
  testWidgets('알림 권한 시트: 알림 받기에서만 OS 요청, 나중에는 답만 기록, 설정의 알림 줄', (
    WidgetTester tester,
  ) async {
    final FakeNotificationAccess notificationAccess = FakeNotificationAccess(
      statusAfterRequest: AppPermissionStatus.denied,
    );
    final MemoryAppPreferenceStore preferenceStore = MemoryAppPreferenceStore();
    final FakeAppSettingsOpener settingsOpener = FakeAppSettingsOpener();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationAccessProvider.overrideWithValue(notificationAccess),
          appPreferenceStoreProvider.overrideWithValue(preferenceStore),
          appSettingsOpenerProvider.overrideWithValue(settingsOpener),
          photoSaveAccessProvider.overrideWithValue(FakePhotoSaveAccess()),
          isAnalysisContinuationSupportedProvider.overrideWithValue(true),
          analysisContinuationPlatformProvider.overrideWithValue(
            FakeAnalysisContinuationPlatform(),
          ),
        ],
        child: MaterialApp(
          theme: buildBsTheme(),
          home: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) => Scaffold(
              body: Column(
                children: <Widget>[
                  TextButton(
                    onPressed: () =>
                        AnalysisNotificationPromptSheet.show(context, ref),
                    child: const Text('open'),
                  ),
                  const PermissionSettingsSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 아직 묻지 않음: 설정 열기 없이 안내 값
    expect(
      find.text(PermissionSettingsSection.notificationNotRequestedLabel),
      findsOneWidget,
    );

    // [나중에]: OS 요청 없이 답만 기록
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(AnalysisNotificationPromptSheet.title), findsOneWidget);
    await tester.tap(find.text(AnalysisNotificationPromptSheet.declineLabel));
    await tester.pumpAndSettle();
    expect(find.text(AnalysisNotificationPromptSheet.title), findsNothing);
    expect(notificationAccess.requestCount, 0);
    expect(
      await preferenceStore.readBool(
        AnalysisNotificationPromptNotifier.hasAnsweredPreferenceKey,
      ),
      isTrue,
    );

    // [알림 받기]: OS 요청 > 거절이면 설정의 알림 줄이 꺼짐 + 설정 열기
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AnalysisNotificationPromptSheet.acceptLabel));
    await tester.pumpAndSettle();
    expect(notificationAccess.requestCount, 1);
    expect(find.text(PermissionSettingsSection.deniedLabel), findsOneWidget);
    await tester.tap(find.text(BsLabels.openSettings));
    expect(settingsOpener.openCount, 1);
  });
}
