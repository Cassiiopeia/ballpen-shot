import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_draft_notifier.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox_delivery.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_providers.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
import 'package:ballpen_shot/features/field_feedback/data/http_field_feedback_server.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'field_feedback_server_contract.dart';
import 'field_feedback_test_fakes.dart';

final FieldFeedbackServerContract _contract =
    FieldFeedbackServerContract.shared;

Map<String, Object?> _validSessionStart() => FieldDebugSession(
  localSessionId: 'contract-1',
  videoPath: '/videos/swing.mp4',
  modeName: AnalysisAccuracyMode.fast.name,
  startedAt: DateTime(2026, 12, 5),
).toSessionStartJson();

/// 거절 예외의 상태 코드·오류 코드 (통과면 null)
Future<(int, String?)?> _rejectionOf(Future<Object?> request) async {
  try {
    await request;
    return null;
  } on FieldFeedbackRejectedException catch (rejection) {
    return (rejection.statusCode, rejection.errorCode);
  }
}

void main() {
  testRows('현장 피드백 서버 계약: 앱 값·가짜 서버 검증이 서버 계약 원본과 같음', <
    String,
    FutureOr<void> Function()
  >{
    '앱 분석 방식 이름 = 서버 허용 mode (설정 방식은 그대로 세션 mode 로 감)': () {
      expect(
        AnalysisAccuracyMode.values.map(
          (AnalysisAccuracyMode mode) => mode.name,
        ),
        _contract.acceptedModes,
      );
    },
    '앱 세션 시작 본문: 객체 필드 전부 객체, 계약 검사 통과': () {
      final Map<String, Object?> sessionStart = _validSessionStart();
      for (final String objectField in _contract.sessionObjectFields) {
        expect(sessionStart[objectField], isA<Map<Object?, Object?>>());
      }
      expect(_contract.rejectionForSessionStart(sessionStart), isNull);
    },
    '앱 사건 나눠 보내기 크기 <= 서버 줄 수 한도': () {
      expect(
        FieldFeedbackOutboxDelivery.maximumEventsPerRequest,
        lessThanOrEqualTo(_contract.maximumEventLinesPerRequest),
      );
    },
    '가짜 서버 세션 생성 거절: mode 밖 400, 객체 아닌 필드(null 포함) 400, 크기 초과 413, 객체 필드 빠짐은 통과':
        () async {
          final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
          final Map<String, (int, String?)?> expectedRejectionByCase =
              <String, (int, String?)?>{
                'unknown mode': (400, 'invalid_field'),
                'null device': (400, 'invalid_field'),
                'text app': (400, 'invalid_field'),
                'oversized video_meta': (413, 'payload_too_large'),
                'missing object fields': null,
              };
          final Map<String, Map<String, Object?>> sessionStartByCase =
              <String, Map<String, Object?>>{
                'unknown mode': <String, Object?>{
                  ..._validSessionStart(),
                  'mode': 'unknown',
                },
                'null device': <String, Object?>{
                  ..._validSessionStart(),
                  'device': null,
                },
                'text app': <String, Object?>{
                  ..._validSessionStart(),
                  'app': 'x',
                },
                'oversized video_meta': <String, Object?>{
                  ..._validSessionStart(),
                  'video_meta': <String, Object?>{
                    'fileName': 'x' * _contract.maximumSessionRequestBytes,
                  },
                },
                'missing object fields': <String, Object?>{
                  'mode': _contract.acceptedModes.first,
                },
              };
          for (final String caseName in expectedRejectionByCase.keys) {
            expect(
              await _rejectionOf(
                server.createSession(sessionStartByCase[caseName]!),
              ),
              expectedRejectionByCase[caseName],
              reason: caseName,
            );
          }
        },
    '가짜 서버 사건 거절: 줄 수 한도 초과 413 too_many_lines, 한도까지는 받음': () async {
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
      List<Map<String, Object?>> eventsOf(int count) => <Map<String, Object?>>[
        for (int index = 0; index < count; index++)
          <String, Object?>{'t': index},
      ];
      final int lineLimit = _contract.maximumEventLinesPerRequest;
      expect(
        await _rejectionOf(
          server.postEvents('session1', eventsOf(lineLimit + 1)),
        ),
        (413, 'too_many_lines'),
      );
      expect(
        await _rejectionOf(server.postEvents('session1', eventsOf(lineLimit))),
        isNull,
      );
    },
    '앱 묶음 업로드: JSON 파트 파일 이름 = 서버가 재전송마다 보존하는 파일(계약), 서버 계약 응답(bundle_version 포함)을 읽음':
        () async {
          // 계약 키 전부를 담은 응답 (값은 시험용)
          final Map<String, Object?> contractResponse = <String, Object?>{
            'issue_url': 'https://example.invalid/issues/1',
            'issue_status': 'exists',
            'session_path': '20261206/020924_test_0123456789abcdef',
            'bundle_version': 2,
          };
          expect(
            contractResponse.keys.toSet(),
            _contract.bundleResponseKeys.toSet(),
          );
          final Directory workDirectory = Directory.systemTemp.createTempSync(
            'field_feedback_resend_',
          );
          final HttpServer localServer = await HttpServer.bind(
            InternetAddress.loopbackIPv4,
            0,
          );
          final List<String> sentJsonPartFileNames = <String>[];
          localServer.listen((HttpRequest request) async {
            final String body = utf8.decode(
              await request.expand((List<int> chunk) => chunk).toList(),
              allowMalformed: true,
            );
            sentJsonPartFileNames.addAll(
              RegExp(
                r'name="(?:debug|note)"; filename="([^"]+)"',
              ).allMatches(body).map((Match match) => match.group(1)!),
            );
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(contractResponse));
            await request.response.close();
          });
          try {
            final File videoFile = File('${workDirectory.path}/swing.mp4')
              ..writeAsBytesSync(<int>[0, 0, 0, 24, 102, 116, 121, 112]);
            final FieldFeedbackBundleReceipt receipt =
                await HttpFieldFeedbackServer(
                  baseUrl: 'http://127.0.0.1:${localServer.port}/',
                  token: 'test-token',
                ).uploadBundle('0123456789abcdef', (
                  videoPath: videoFile.path,
                  debugJsonBytes: utf8.encode('{"totalMs":1}'),
                  noteJsonBytes: utf8.encode('{"memo":"다시 보냄"}'),
                ), onProgress: (double sentFraction) {});
            expect(sentJsonPartFileNames, _contract.versionedFileNames);
            expect(receipt.issueUrl, 'https://example.invalid/issues/1');
            expect(receipt.issueStatus, 'exists');
          } finally {
            await localServer.close(force: true);
            workDirectory.deleteSync(recursive: true);
          }
        },
    '같은 영상을 다른 메모로 다시 보내면 새 서버 세션 없이 같은 세션에 묶음 2번 (이전 판 보존은 서버 몫)': () async {
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
      final FieldFeedbackLiveSender sender = FieldFeedbackLiveSender(
        recorder: FieldDebugRecorder(),
        server: server,
        outboxStore: MemoryFieldFeedbackOutboxStore(),
        metaReader: FakeFieldFeedbackMetaReader(),
      );
      final ProviderContainer container = ProviderContainer(
        overrides: [
          fieldFeedbackServicesProvider.overrideWithValue((
            sender: sender,
            server: server,
          )),
        ],
      );
      addTearDown(container.dispose);
      final FieldFeedbackDraftNotifier draft = container.read(
        fieldFeedbackDraftProvider.notifier,
      );
      for (final String memo in <String>['곡선이 삐뚤빼뚤', '내리꽂는 공이 안 잡힘']) {
        // 보낸 초안은 시트를 다시 열면 새로 시작 (같은 영상)
        draft
          ..openFor('/videos/swing.mp4')
          ..updateMemo(memo);
        await draft.send(modeName: 'fast', editorResult: null);
        expect(
          container.read(fieldFeedbackDraftProvider).status,
          FieldFeedbackSendStatus.sent,
        );
      }
      expect(server.createdSessions, hasLength(1));
      expect(server.bundleSessionIds, <String>['session1', 'session1']);
      expect(
        server.receivedNotes.map((Map<String, Object?> note) => note['memo']),
        <Object?>['곡선이 삐뚤빼뚤', '내리꽂는 공이 안 잡힘'],
      );
    },
  });
}
