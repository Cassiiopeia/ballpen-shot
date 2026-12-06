import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_send_policy.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
import 'package:ballpen_shot/features/field_feedback/data/http_field_feedback_server.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'field_feedback_auto_report_rows.dart';
import 'field_feedback_test_fakes.dart';

FieldFeedbackRejectedException _rejected(
  int statusCode,
  FieldFeedbackEndpoint endpoint,
) => FieldFeedbackRejectedException(statusCode, endpoint);

void main() {
  testRows('현장 피드백 보내기 실패: 거절된 세션이 뒤 세션을 막지 않음, 간격 늘려 다시 보내기, 서버 거절 사유 로그, 자동 전송', <
    String,
    FutureOr<void> Function()
  >{
    '0.35.0 재현: 지난 실행의 mode=unknown 상한 실패 세션(400)은 버리고 다음 분석 세션은 보냄': () async {
      AppLogger.clearForTest();
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
      final MemoryFieldFeedbackOutboxStore store =
          MemoryFieldFeedbackOutboxStore();
      await store.save(
        FieldFeedbackOutboxEntry(
          localSessionId: 'retry-exhausted-1',
          sessionStart: <String, Object?>{'mode': 'unknown'},
          pendingEvents: <Map<String, Object?>>[
            <String, Object?>{'t': 0, 'type': 'start'},
            <String, Object?>{'t': 0, 'type': 'note'},
            <String, Object?>{'t': 0, 'type': 'fail'},
          ],
        ),
      );
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender sender = createTestLiveSender(
        recorder,
        server,
        store,
      );
      await sender.start();
      sender.dispose();
      expect(store.savedJsonById, isEmpty);
      expect(
        AppLogger.recentLines().join('\n'),
        contains(
          'session rejected > dropped : events=3 : '
          'FieldFeedbackRejectedException: 400 sessions : invalid_field : mode must be one of quickest,fast,best',
        ),
      );

      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'fast');
      await sender.flush();
      expect(server.createdSessions.single['mode'], 'fast');
      expect(
        server.receivedEvents.map(
          (Map<String, Object?> event) => event['type'],
        ),
        <Object?>['start'],
      );
    },
    '오래 쌓인 사건은 200건씩 나눠 보냄 (서버 한도 1000줄)': () async {
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
        ..isOnline = false;
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender sender = createTestLiveSender(
        recorder,
        server,
        MemoryFieldFeedbackOutboxStore(),
      );
      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'best');
      for (int index = 0; index < 449; index++) {
        recorder.onNoted('line $index');
      }
      await sender.flush();
      server.isOnline = true;
      await sender.flush();
      expect(server.postedEventBatchSizes, <int>[200, 200, 50]);
    },
    '사건 보내기 404(서버 세션 없음) > 다음 보내기에서 세션을 다시 만들어 이어 보냄': () async {
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender sender = createTestLiveSender(
        recorder,
        server,
        MemoryFieldFeedbackOutboxStore(),
      );
      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'fast');
      await sender.flush();
      server.nextEventsRejectionStatusCode = 404;
      recorder.onNoted('after retention');
      await sender.flush();
      await sender.flush();
      expect(server.createdSessions, hasLength(2));
      expect(server.receivedEvents.last['line'], 'after retention');
    },
    '실패 판정: 생성 4xx 버림, 사건 404 세션 재생성, 사건 4xx 묶음 버림, 인증·요청 수·5xx·연결은 나중에': () {
      final Map<Object, FieldFeedbackFailureAction> expectedActionByError =
          <Object, FieldFeedbackFailureAction>{
            _rejected(400, FieldFeedbackEndpoint.createSession):
                FieldFeedbackFailureAction.dropEntry,
            _rejected(413, FieldFeedbackEndpoint.createSession):
                FieldFeedbackFailureAction.dropEntry,
            _rejected(404, FieldFeedbackEndpoint.postEvents):
                FieldFeedbackFailureAction.recreateServerSession,
            _rejected(400, FieldFeedbackEndpoint.postEvents):
                FieldFeedbackFailureAction.dropSentEvents,
            _rejected(401, FieldFeedbackEndpoint.createSession):
                FieldFeedbackFailureAction.retryLater,
            _rejected(429, FieldFeedbackEndpoint.postEvents):
                FieldFeedbackFailureAction.retryLater,
            _rejected(503, FieldFeedbackEndpoint.createSession):
                FieldFeedbackFailureAction.retryLater,
            const SocketException('offline'):
                FieldFeedbackFailureAction.retryLater,
          };
      expectedActionByError.forEach((
        Object error,
        FieldFeedbackFailureAction expectedAction,
      ) {
        expect(
          FieldFeedbackSendPolicy.actionFor(error),
          expectedAction,
          reason: '$error',
        );
      });
    },
    '연속 실패 간격: 10초 > 20초 > 40초 ... 최대 5분, 성공하면 바로': () {
      DateTime now = DateTime(2026, 12, 5, 12);
      final FieldFeedbackRetryBackoff backoff = FieldFeedbackRetryBackoff(
        readNow: () => now,
      );
      expect(backoff.isAttemptDue, isTrue);
      for (final int expectedDelaySeconds in <int>[
        10,
        20,
        40,
        80,
        160,
        300,
        300,
      ]) {
        backoff.recordFailure();
        now = now.add(Duration(seconds: expectedDelaySeconds - 1));
        expect(backoff.isAttemptDue, isFalse, reason: '$expectedDelaySeconds');
        now = now.add(const Duration(seconds: 1));
        expect(backoff.isAttemptDue, isTrue, reason: '$expectedDelaySeconds');
      }
      backoff.recordFailure();
      backoff.recordSuccess();
      expect(backoff.isAttemptDue, isTrue);
      expect(backoff.consecutiveFailureCount, 0);
    },
    '연결 실패 뒤 자동 보내기(진행 시계)는 기다리고, 직접 보내기는 바로 시도': () async {
      DateTime now = DateTime(2026, 12, 5, 12);
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
        ..isOnline = false;
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender sender = FieldFeedbackLiveSender(
        recorder: recorder,
        server: server,
        outboxStore: MemoryFieldFeedbackOutboxStore(),
        metaReader: FakeFieldFeedbackMetaReader(),
        backoff: FieldFeedbackRetryBackoff(readNow: () => now),
      );
      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'fast');
      await sender.flush();
      server.isOnline = true;
      // 실시간 사건(단계 시작, 바로 보냄)이 와도 기다리는 중이면 건너뜀
      recorder.onStageStarted('motion');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(server.createdSessions, isEmpty);
      // 자동 1회 + 직접 1회 실패 > 기다림이 끝난 뒤
      now = now.add(FieldFeedbackRetryBackoff.maximumDelay);
      recorder.onStageStarted('flight');
      await sender.flush();
      expect(server.createdSessions, hasLength(1));
      expect(
        server.receivedEvents.map(
          (Map<String, Object?> event) => event['type'],
        ),
        <Object?>['start', 'stage_start', 'stage_start'],
      );
    },
    'HTTP 거절: 서버 오류 응답 {error, detail} 이 예외 문구에 남음 (경로 대신 요청 종류)': () async {
      final HttpServer localServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      localServer.listen((HttpRequest request) async {
        await utf8.decodeStream(request);
        request.response
          ..statusCode = 400
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, String>{
              'error': 'invalid_field',
              'detail': 'mode must be one of quickest,fast,best',
            }),
          );
        await request.response.close();
      });
      try {
        final HttpFieldFeedbackServer client = HttpFieldFeedbackServer(
          baseUrl: 'http://127.0.0.1:${localServer.port}/',
          token: 'test-token',
        );
        await expectLater(
          client.createSession(<String, Object?>{'mode': 'unknown'}),
          throwsA(
            isA<FieldFeedbackRejectedException>()
                .having(
                  (FieldFeedbackRejectedException error) => error.toString(),
                  'text',
                  'FieldFeedbackRejectedException: 400 sessions : invalid_field : mode must be one of quickest,fast,best',
                )
                .having(
                  (FieldFeedbackRejectedException error) => error.endpoint,
                  'endpoint',
                  FieldFeedbackEndpoint.createSession,
                ),
          ),
        );
      } finally {
        await localServer.close(force: true);
      }
    },
    ...fieldFeedbackAutoReportRows,
  });
}
