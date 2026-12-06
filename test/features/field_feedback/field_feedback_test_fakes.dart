import 'dart:convert';

import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_meta_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

import 'field_feedback_server_contract.dart';

/// 시험용 서버: 연결 여부를 바꿀 수 있고 받은 세션·사건·묶음을 기록
/// 요청 검증은 서버와 같은 계약 원본(FieldFeedbackServerContract)으로: 세션 객체 필드·mode·kind·크기, 사건 크기·줄 수, 묶음 JSON 크기·영상 생략 허용 종류
class FakeFieldFeedbackServer implements FieldFeedbackServer {
  bool isOnline = true;
  // 다음 사건 보내기 1회를 이 상태 코드로 거절 (null 이면 받음)
  int? nextEventsRejectionStatusCode;
  // 사건 보내기 요청마다 받은 사건 수
  final List<int> postedEventBatchSizes = <int>[];
  final List<Map<String, Object?>> createdSessions = <Map<String, Object?>>[];
  final List<Map<String, Object?>> receivedEvents = <Map<String, Object?>>[];
  final List<Map<String, Object?>> receivedNotes = <Map<String, Object?>>[];
  // 받은 묶음 debug.json (자동 전송 내용 확인)
  final List<Map<String, Object?>> receivedDebugJsons =
      <Map<String, Object?>>[];
  final List<String> bundleSessionIds = <String>[];

  void _throwIfOffline() {
    if (!isOnline) throw StateError('offline (fake)');
  }

  @override
  Future<String> createSession(Map<String, Object?> sessionStart) async {
    _throwIfOffline();
    final FieldFeedbackRejectedException? rejection =
        FieldFeedbackServerContract.shared.rejectionForSessionStart(
          sessionStart,
        );
    if (rejection != null) throw rejection;
    createdSessions.add(sessionStart);
    return 'session${createdSessions.length}';
  }

  @override
  Future<void> postEvents(
    String sessionId,
    List<Map<String, Object?>> events,
  ) async {
    _throwIfOffline();
    final int? rejectionStatusCode = nextEventsRejectionStatusCode;
    if (rejectionStatusCode != null) {
      nextEventsRejectionStatusCode = null;
      throw FieldFeedbackRejectedException(
        rejectionStatusCode,
        FieldFeedbackEndpoint.postEvents,
      );
    }
    final FieldFeedbackRejectedException? rejection =
        FieldFeedbackServerContract.shared.rejectionForEvents(events);
    if (rejection != null) throw rejection;
    postedEventBatchSizes.add(events.length);
    receivedEvents.addAll(events);
  }

  // 'sessionN' > createdSessions 위치
  static int _sessionIndexOf(String sessionId) =>
      int.parse(sessionId.substring('session'.length)) - 1;

  @override
  Future<FieldFeedbackBundleReceipt> uploadBundle(
    String sessionId,
    FieldFeedbackBundle bundle, {
    required void Function(double sentFraction) onProgress,
  }) async {
    _throwIfOffline();
    final FieldFeedbackRejectedException? rejection =
        FieldFeedbackServerContract.shared.rejectionForBundleParts(
          debugBytes: bundle.debugJsonBytes.length,
          noteBytes: bundle.noteJsonBytes.length,
        );
    if (rejection != null) throw rejection;
    if (bundle.videoPath == null) {
      final Object? sessionKind =
          createdSessions[_sessionIndexOf(sessionId)]['kind'];
      final FieldFeedbackRejectedException? missingVideoRejection =
          FieldFeedbackServerContract.shared.rejectionForMissingVideo(
            sessionKind is String ? sessionKind : null,
          );
      if (missingVideoRejection != null) throw missingVideoRejection;
    }
    onProgress(0.5);
    receivedDebugJsons.add(
      jsonDecode(utf8.decode(bundle.debugJsonBytes)) as Map<String, Object?>,
    );
    bundleSessionIds.add(sessionId);
    receivedNotes.add(
      jsonDecode(utf8.decode(bundle.noteJsonBytes)) as Map<String, Object?>,
    );
    onProgress(1);
    return (
      issueUrl: 'https://example.invalid/issues/1',
      issueStatus: 'created',
    );
  }
}

/// 시험용 보관소 (메모리, 저장 시 사본)
class MemoryFieldFeedbackOutboxStore implements FieldFeedbackOutboxStore {
  final Map<String, Map<String, Object?>> savedJsonById =
      <String, Map<String, Object?>>{};

  @override
  Future<List<FieldFeedbackOutboxEntry>> readAll() async =>
      <FieldFeedbackOutboxEntry>[
        for (final Map<String, Object?> json in savedJsonById.values)
          ?FieldFeedbackOutboxEntry.fromJson(
            jsonDecode(jsonEncode(json)) as Map<String, Object?>,
          ),
      ];

  @override
  Future<void> save(FieldFeedbackOutboxEntry entry) async =>
      savedJsonById[entry.localSessionId] =
          jsonDecode(jsonEncode(entry.toJson())) as Map<String, Object?>;

  @override
  Future<void> remove(String localSessionId) async =>
      savedJsonById.remove(localSessionId);
}

/// 시험용 시작 정보 (고정 값)
class FakeFieldFeedbackMetaReader implements FieldFeedbackMetaReader {
  @override
  Future<Map<String, Object?>> readApp() async => <String, Object?>{
    'version': '0.0.0',
  };

  @override
  Future<Map<String, Object?>> readDevice() async => <String, Object?>{
    'model': 'test',
  };

  @override
  Future<Map<String, Object?>> readVideo(String videoPath) async =>
      <String, Object?>{'fileName': videoPath.split('/').last};
}

/// 시험용 전송기: 기록기·서버·보관소 연결 (시작 정보는 고정 값)
FieldFeedbackLiveSender createTestLiveSender(
  FieldDebugRecorder recorder,
  FakeFieldFeedbackServer server,
  MemoryFieldFeedbackOutboxStore store,
) => FieldFeedbackLiveSender(
  recorder: recorder,
  server: server,
  outboxStore: store,
  metaReader: FakeFieldFeedbackMetaReader(),
);
