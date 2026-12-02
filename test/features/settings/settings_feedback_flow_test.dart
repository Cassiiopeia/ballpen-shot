import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/settings/application/diagnostic_report.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/application/feedback_submitter.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/feedback_diagnostics_toggle.dart';
import '../home/home_page_test_harness.dart';

const DiagnosticReport _report = DiagnosticReport(
  appVersion: '0.7.1 (18)',
  deviceDescription: 'ios Version 18.1',
  analysisSummaries: <String>['analysis 내 스윙.mp4\nresult : success'],
  logLines: <String>['09:00:00.000 I [app launch] started'],
);

void main() {
  late List<String> sentBodies;
  late List<Override> overrides;

  setUp(() {
    sentBodies = <String>[];
    overrides = <Override>[
      appVersionProvider.overrideWith((Ref ref) => '0.7.1 (18)'),
      diagnosticReportProvider.overrideWith((Ref ref) => _report),
      feedbackSubmitterProvider.overrideWithValue(
        FeedbackSubmitter(
          recipient: 'to@example.com',
          launchMailCompose: (Uri mailUri) async {
            sentBodies.add(Uri.decodeComponent(mailUri.query));
            return true;
          },
          writeClipboard: (String text) async {},
        ),
      ),
    ];
  });

  Future<void> openFeedbackPage(WidgetTester tester) async {
    await pumpHomePage(tester, extraOverrides: overrides);
    await tester.tap(find.bySemanticsLabel('설정'));
    await tester.pumpAndSettle();
    expect(find.text('앱 버전'), findsOneWidget);
    expect(find.text('0.7.1 (18)'), findsOneWidget);
    await tester.tap(find.text('의견 보내기'));
    await tester.pumpAndSettle();
  }

  testWidgets('홈 > 설정 > 의견 보내기: 체크 기본 켜짐이고 첨부 미리보기에 파일 이름이 보임', (
    WidgetTester tester,
  ) async {
    await openFeedbackPage(tester);
    expect(find.text(FeedbackDiagnosticsToggle.label), findsOneWidget);
    expect(find.text('함께 보내는 내용'), findsOneWidget);
    expect(find.textContaining('analysis 내 스윙.mp4'), findsOneWidget);
    expect(find.textContaining('[device] ios Version 18.1'), findsOneWidget);
  });

  testWidgets('체크를 끄면 미리보기가 사라지고 의견만 메일 본문에 담김', (WidgetTester tester) async {
    await openFeedbackPage(tester);
    await tester.enterText(find.byType(TextField), '궤적이 어긋나요');
    await tester.tap(find.text(FeedbackDiagnosticsToggle.label));
    await tester.pumpAndSettle();
    expect(find.text('함께 보내는 내용'), findsNothing);

    await tester.tap(find.text('메일 보내기'));
    await tester.pumpAndSettle();
    expect(sentBodies.single, contains('body=궤적이 어긋나요'));
    expect(sentBodies.single, isNot(contains('diagnostics')));
  });

  testWidgets('체크가 켜져 있으면 메일 본문에 의견과 진단이 함께 담김', (WidgetTester tester) async {
    await openFeedbackPage(tester);
    await tester.enterText(find.byType(TextField), '궤적이 어긋나요');
    await tester.pump();
    await tester.tap(find.text('메일 보내기'));
    await tester.pumpAndSettle();
    expect(sentBodies.single, contains('궤적이 어긋나요'));
    expect(sentBodies.single, contains('--- diagnostics ---'));
    expect(sentBodies.single, contains('analysis 내 스윙.mp4'));
  });

  testWidgets('체크를 끄고 의견도 비어 있으면 보내기 버튼이 동작하지 않음', (WidgetTester tester) async {
    await openFeedbackPage(tester);
    await tester.tap(find.text(FeedbackDiagnosticsToggle.label));
    await tester.pumpAndSettle();
    await tester.tap(find.text('메일 보내기'));
    await tester.pumpAndSettle();
    expect(sentBodies, isEmpty);
  });
}
