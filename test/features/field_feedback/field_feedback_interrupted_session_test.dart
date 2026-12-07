import 'dart:async';

import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'field_feedback_test_fakes.dart';

List<Object?> _typesOf(FakeFieldFeedbackServer server) => server.receivedEvents
    .map((Map<String, Object?> event) => event['type'])
    .toList();

void main() {
  testRows(
    '현장 피드백: 앱이 끊겨 마감 못 보낸 세션은 다음 실행에서 취소로 마감',
    <String, FutureOr<void> Function()>{
      '진행 중 세션이 끊기면: 다음 실행 start 가 cancel(process_ended, 직전 종료 사유) 을 같은 서버 세션에 보내고 파일 지움':
          () async {
            final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
            final MemoryFieldFeedbackOutboxStore store =
                MemoryFieldFeedbackOutboxStore();
            final FieldDebugRecorder recorder = FieldDebugRecorder();
            final FieldFeedbackLiveSender firstSender = FieldFeedbackLiveSender(
              recorder: recorder,
              server: server,
              outboxStore: store,
              metaReader: FakeFieldFeedbackMetaReader(),
            );
            recorder.beginAnalysis(
              videoPath: '/videos/swing.mp4',
              modeName: 'fast',
            );
            await firstSender.flush();
            // 마감 없이 프로세스 종료: 진행 중 세션이 파일에 남아 있어야 함
            expect(store.savedJsonById, hasLength(1));
            expect(
              store.savedJsonById.values.single['serverSessionId'],
              'session1',
            );
            expect(_typesOf(server), <Object?>['start']);

            final FieldFeedbackLiveSender nextSender = createTestLiveSender(
              FieldDebugRecorder(),
              server,
              store,
            );
            const Map<String, Object?> previousExit = <String, Object?>{
              'exitReason': 'userRequested',
              'rawReasonCode': 10,
              'exitedAt': '2026-12-06T21:29:00.000',
            };
            await nextSender.start(previousExit: previousExit);
            nextSender.dispose();
            expect(_typesOf(server), <Object?>['start', 'cancel']);
            final Map<String, Object?> cancelEvent = server.receivedEvents.last;
            expect(cancelEvent['reason'], 'process_ended');
            expect(cancelEvent['previousExit'], previousExit);
            expect(cancelEvent['outcome'], 'abandoned');
            expect(server.createdSessions, hasLength(1));
            expect(store.savedJsonById, isEmpty);
          },
      '이미 마감 사건이 쌓여 있던 세션은 취소를 더하지 않음': () async {
        final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
          ..isOnline = false;
        final MemoryFieldFeedbackOutboxStore store =
            MemoryFieldFeedbackOutboxStore();
        final FieldDebugRecorder recorder = FieldDebugRecorder();
        final FieldFeedbackLiveSender offlineSender = FieldFeedbackLiveSender(
          recorder: recorder,
          server: server,
          outboxStore: store,
          metaReader: FakeFieldFeedbackMetaReader(),
        );
        recorder.beginAnalysis(
          videoPath: '/videos/swing.mp4',
          modeName: 'fast',
        );
        recorder.onAnalysisFinished((
          outcome: 'failed',
          summaryLines: const <String>[],
          error: StateError('boom'),
          stackTrace: null,
          analysisResult: null,
        ));
        await offlineSender.flush();

        server.isOnline = true;
        final FieldFeedbackLiveSender nextSender = createTestLiveSender(
          FieldDebugRecorder(),
          server,
          store,
        );
        await nextSender.start();
        nextSender.dispose();
        expect(_typesOf(server), <Object?>['start', 'fail']);
      },
    },
  );
}
