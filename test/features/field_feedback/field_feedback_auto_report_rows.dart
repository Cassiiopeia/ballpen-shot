import 'dart:async';
import 'dart:convert';

import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/features/field_feedback/application/abnormal_exit_judge.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_report.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'field_feedback_test_fakes.dart';

/// 시험용 자동 전송 보관소 (메모리, 저장 시 사본 = 앱 재시작 사이에 남는 파일 대역)
class _MemoryAutoReportStore implements FieldFeedbackAutoReportStore {
  final Map<String, String> pendingJsonByKey = <String, String>{};
  final List<String> sentEventKeys = <String>[];

  @override
  Future<List<FieldFeedbackAutoReport>> readPending() async =>
      <FieldFeedbackAutoReport>[
        for (final String json in pendingJsonByKey.values)
          ?FieldFeedbackAutoReport.fromJson(jsonDecode(json)),
      ];

  @override
  Future<void> savePending(FieldFeedbackAutoReport report) async =>
      pendingJsonByKey[report.eventKey] = jsonEncode(report.toJson());

  @override
  Future<void> removePending(String eventKey) async =>
      pendingJsonByKey.remove(eventKey);

  @override
  Future<Set<String>> readSentEventKeys() async => sentEventKeys.toSet();

  @override
  Future<void> addSentEventKey(String eventKey) async =>
      sentEventKeys.add(eventKey);
}

// 직전 프로세스: iOS 포그라운드 분석 중 끊김 (메모리 한도 추정)
const Map<String, Object?> _lowMemoryExit = <String, Object?>{
  'exitReason': 'lowMemoryLikely',
  'lastLifecycleChangedAt': '2026-12-06T05:20:00.000',
  'hasAnalyzingMarker': true,
  'lastAnalysis': <String, Object?>{
    'local_session_id': 'live-1',
    'mode': 'best',
    'savedAt': '2026-12-06T05:21:00.000',
    'outcome': null,
  },
  'appLog': <String>['[analysis queue] job started : job=1'],
};

FieldFeedbackAutoReporter _createReporter(
  FakeFieldFeedbackServer server,
  _MemoryAutoReportStore store, {
  Map<String, Object?>? previousProcess = _lowMemoryExit,
}) => FieldFeedbackAutoReporter(
  server: server,
  store: store,
  metaReader: FakeFieldFeedbackMetaReader(),
  findSessionFor: (_) => null,
  readLatestAnalysisSummary: () => null,
  readPreviousProcess: () => previousProcess,
);

/// 자동 전송 확인 행 (#248): 비정상 종료 판정, 한 번만, 못 보내면 다음 실행, 분석 실패 영상 없이
/// 보내기 실패 표(field_feedback_send_failure_test.dart)에 이어 붙여 실행 (시험 수 예산 #109)
final TestRows
fieldFeedbackAutoReportRows = <String, FutureOr<void> Function()>{
  '판정: 종료 사유·분석 중 끊김은 비정상, 업데이트·정상 끝은 정상': () {
    expect(
      AbnormalExitJudge.findAbnormalReason(_lowMemoryExit),
      'lowMemoryLikely',
    );
    expect(
      AbnormalExitJudge.findAbnormalReason(<String, Object?>{
        'exitReason': 'packageUpdated',
        'hasAnalyzingMarker': true,
      }),
      isNull,
    );
    expect(
      AbnormalExitJudge.findAbnormalReason(<String, Object?>{
        'exitReason': 'systemOrUser',
        'lastAnalysis': <String, Object?>{'outcome': null},
      }),
      AbnormalExitJudge.analysisInterruptedReason,
    );
    expect(
      AbnormalExitJudge.findAbnormalReason(<String, Object?>{
        'exitReason': 'unknown',
        'lastAnalysis': <String, Object?>{'outcome': 'success'},
      }),
      isNull,
    );
  },
  '비정상 종료 1건 전송 (영상 없이 auto_crash), 같은 직전 프로세스는 다음 실행에서 다시 안 보냄': () async {
    final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
    final _MemoryAutoReportStore store = _MemoryAutoReportStore();
    await _createReporter(server, store).start();
    await _createReporter(server, store).start();
    expect(server.bundleSessionIds, hasLength(1));
    expect(server.createdSessions.single['kind'], 'auto_crash');
    expect(server.createdSessions.single['mode'], 'best');
    final Map<String, Object?> autoReport =
        server.receivedDebugJsons.single['autoReport']! as Map<String, Object?>;
    expect(autoReport['reason'], 'lowMemoryLikely');
    expect(server.receivedDebugJsons.single['previousProcess'], isNotNull);
    expect(store.pendingJsonByKey, isEmpty);
  },
  '네트워크 없으면 저장 > 다음 실행에서 다시 보냄': () async {
    final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
      ..isOnline = false;
    final _MemoryAutoReportStore store = _MemoryAutoReportStore();
    await _createReporter(server, store).start();
    expect(store.pendingJsonByKey, hasLength(1));
    server.isOnline = true;
    await _createReporter(server, store, previousProcess: null).start();
    expect(server.bundleSessionIds, hasLength(1));
    expect(store.pendingJsonByKey, isEmpty);
  },
  '분석 실패는 auto_failure 로 사유·대기열 상태와 함께, 영상 없는 의견 보내기 묶음은 서버가 거절': () async {
    final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
    final _MemoryAutoReportStore store = _MemoryAutoReportStore();
    await _createReporter(
      server,
      store,
      previousProcess: null,
    ).reportAnalysisFailure((
      videoPath: '/videos/swing.mp4',
      modeName: 'fast',
      trigger: 'queueJobFailed',
      failureReasonName: 'platformCall',
      errorText: 'PlatformException(read_failed)',
      attemptCount: null,
      shotAnalysis: null,
      queueJobs: <Map<String, Object?>>[
        <String, Object?>{'id': 2, 'status': 'failed'},
      ],
    ));
    expect(server.createdSessions.single['kind'], 'auto_failure');
    final Map<String, Object?> autoReport =
        server.receivedDebugJsons.single['autoReport']! as Map<String, Object?>;
    expect(autoReport['reason'], 'platformCall');
    expect(autoReport['queueJobs'], hasLength(1));
    final String manualSessionId = await server.createSession(<String, Object?>{
      'mode': 'fast',
    });
    await expectLater(
      server.uploadBundle(manualSessionId, (
        videoPath: null,
        debugJsonBytes: utf8.encode('{}'),
        noteJsonBytes: utf8.encode('{}'),
      ), onProgress: (_) {}),
      throwsA(anything),
    );
  },
  'Android 크래시 스택 (#281): 이메일·폴더 가림, 16KB 제한, 종료 사유 못 읽어도 유지': () {
    final String longTrace =
        'jvmUncaught thread=main at=1\n'
        'java.lang.IllegalStateException: /data/user/0/app/files/a.bin owner a@b.com\n'
        '${'\tat kr.App.run(App.kt:1)\n' * 2000}';
    final PreviousProcessExit crashed = PreviousProcessExit.fromChannelMap(
      <String, Object?>{
        'reason': 'crash',
        'rawReasonCode': 4,
        'crashTrace': longTrace,
      },
    );
    final String trace = crashed.toJson()['crashTrace']! as String;
    expect(trace, startsWith('jvmUncaught thread=main'));
    expect(trace, contains('<dir>/a.bin owner <email>'));
    expect(trace, contains('\n\tat kr.App.run'));
    expect(
      trace.length,
      lessThanOrEqualTo(PreviousProcessExit.maximumCrashTraceLength + 3),
    );
    expect(
      PreviousProcessExit.fromChannelMap(<String, Object?>{
        'reason': 'unknown',
        'crashTrace': 'jvmUncaught thread=main',
      }).crashTrace,
      'jvmUncaught thread=main',
    );
  },
};
