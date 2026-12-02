import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/settings/application/diagnostic_report.dart';
import 'package:ballpen_shot/features/settings/application/feedback_message_builder.dart';
import 'package:ballpen_shot/features/settings/application/feedback_submitter.dart';

const DiagnosticReport _report = DiagnosticReport(
  appVersion: '0.7.1 (18)',
  deviceDescription: 'ios Version 18.1',
  analysisSummaries: <String>['analysis 내 스윙.mp4\nresult : success'],
  logLines: <String>['09:00:00.000 I [app launch] started'],
);

void main() {
  group('FeedbackMessageBuilder', () {
    test('진단 포함 켜짐: 의견 + 구분선 + 버전·기기·분석 요약·로그', () {
      final String body = FeedbackMessageBuilder.buildBody(
        userMessage: '  궤적이 안 잡혀요  ',
        shouldIncludeDiagnostics: true,
        report: _report,
      );
      expect(body, startsWith('궤적이 안 잡혀요\n\n--- diagnostics ---'));
      expect(body, contains('[app] 0.7.1 (18)'));
      expect(body, contains('[device] ios Version 18.1'));
      expect(body, contains('analysis 내 스윙.mp4'));
      expect(body, contains('[app launch] started'));
    });

    test('진단 포함 꺼짐: 사용자가 쓴 의견만', () {
      final String body = FeedbackMessageBuilder.buildBody(
        userMessage: '궤적이 안 잡혀요',
        shouldIncludeDiagnostics: false,
        report: _report,
      );
      expect(body, '궤적이 안 잡혀요');
    });

    test('진단 포함 켜짐 + 의견 비어 있음: 진단만', () {
      final String body = FeedbackMessageBuilder.buildBody(
        userMessage: '   ',
        shouldIncludeDiagnostics: true,
        report: _report,
      );
      expect(body, startsWith('--- diagnostics ---'));
    });

    test('보낼 내용 판정: 꺼짐 + 의견 없음만 불가', () {
      expect(
        FeedbackMessageBuilder.canSubmit(
          userMessage: '',
          shouldIncludeDiagnostics: false,
        ),
        isFalse,
      );
      expect(
        FeedbackMessageBuilder.canSubmit(
          userMessage: '',
          shouldIncludeDiagnostics: true,
        ),
        isTrue,
      );
      expect(
        FeedbackMessageBuilder.canSubmit(
          userMessage: '의견',
          shouldIncludeDiagnostics: false,
        ),
        isTrue,
      );
    });
  });

  group('FeedbackSubmitter', () {
    late List<String> clipboardTexts;
    late List<Uri> launchedUris;

    FeedbackSubmitter buildSubmitter({
      String recipient = 'to@example.com',
      bool isMailAvailable = true,
      bool shouldThrow = false,
    }) {
      return FeedbackSubmitter(
        recipient: recipient,
        launchMailCompose: (Uri mailUri) async {
          if (shouldThrow) throw StateError('no handler');
          launchedUris.add(mailUri);
          return isMailAvailable;
        },
        writeClipboard: (String text) async => clipboardTexts.add(text),
      );
    }

    setUp(() {
      clipboardTexts = <String>[];
      launchedUris = <Uri>[];
    });

    test('메일 앱이 열리면 복사하지 않음, 제목·본문은 퍼센트 인코딩', () async {
      final FeedbackSubmitOutcome outcome = await buildSubmitter().sendByMail(
        subject: '제목 1',
        body: '본문 a&b',
      );
      expect(outcome, FeedbackSubmitOutcome.mailOpened);
      expect(clipboardTexts, isEmpty);
      expect(launchedUris.single.scheme, 'mailto');
      expect(launchedUris.single.path, 'to@example.com');
      expect(launchedUris.single.toString(), contains('%20'));
      expect(launchedUris.single.toString(), contains('a%26b'));
      expect(launchedUris.single.toString(), isNot(contains('+')));
    });

    test('수신 주소가 비면 메일을 열지 않고 본문 복사', () async {
      final FeedbackSubmitOutcome outcome = await buildSubmitter(
        recipient: '',
      ).sendByMail(subject: 's', body: '본문');
      expect(outcome, FeedbackSubmitOutcome.copiedNoRecipient);
      expect(launchedUris, isEmpty);
      expect(clipboardTexts, <String>['본문']);
    });

    test('메일 앱이 없으면(false) 본문 복사', () async {
      final FeedbackSubmitOutcome outcome = await buildSubmitter(
        isMailAvailable: false,
      ).sendByMail(subject: 's', body: '본문');
      expect(outcome, FeedbackSubmitOutcome.copiedMailUnavailable);
      expect(clipboardTexts, <String>['본문']);
    });

    test('메일 열기에서 예외가 나도 본문 복사', () async {
      final FeedbackSubmitOutcome outcome = await buildSubmitter(
        shouldThrow: true,
      ).sendByMail(subject: 's', body: '본문');
      expect(outcome, FeedbackSubmitOutcome.copiedMailUnavailable);
      expect(clipboardTexts, <String>['본문']);
    });
  });
}
