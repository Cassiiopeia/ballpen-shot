import 'dart:async';

import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox_delivery.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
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
  });
}
