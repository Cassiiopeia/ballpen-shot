import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_providers.dart';
import 'package:ballpen_shot/features/field_feedback/presentation/widgets/field_feedback_button.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_feedback_test_fakes.dart';

void main() {
  testWidgets('피드백 시트: 메모·시점 추가 > 보내기 > note.json 에 메모와 시점, 보냈어요', (
    WidgetTester tester,
  ) async {
    final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
    final FieldFeedbackLiveSender sender = FieldFeedbackLiveSender(
      recorder: FieldDebugRecorder(),
      server: server,
      outboxStore: MemoryFieldFeedbackOutboxStore(),
      metaReader: FakeFieldFeedbackMetaReader(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
          fieldFeedbackServicesProvider.overrideWithValue((
            sender: sender,
            server: server,
          )),
        ],
        child: MaterialApp(
          theme: buildBsTheme(),
          home: Scaffold(
            body: Center(
              child: FieldFeedbackButton(
                videoPath: '/videos/swing.mp4',
                readPlaybackPosition: () => const Duration(milliseconds: 12340),
                readEditorResult: () => null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('피드백 보내기'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '공이 안 잡힘');
    await tester.tap(find.text('이 시점 추가 0:12.34'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '여기서 놓침');
    await tester.tap(find.text('보내기'));
    await tester.pumpAndSettle();

    expect(find.text('보냈어요'), findsOneWidget);
    // 보낸 뒤에는 메모 고칠 수 없음
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    expect(server.receivedNotes.single, <String, Object?>{
      'memo': '공이 안 잡힘',
      'points': <Map<String, Object?>>[
        <String, Object?>{'timeMs': 12340, 'memo': '여기서 놓침'},
      ],
    });
    expect(server.bundleSessionIds, <String>['session1']);
  });
}
