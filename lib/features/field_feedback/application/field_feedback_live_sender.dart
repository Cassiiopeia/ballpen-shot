import 'dart:async';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_meta_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox_delivery.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_send_policy.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 실시간 전송 (테스트 빌드 전용): 분석 시작 시 세션 생성 > 10초마다·단계 바뀔 때 진행 사건 > 끝 사건
/// 보내기는 FieldFeedbackOutboxDelivery 가 차례대로, 실패하면 앱 안 파일에 쌓아 다시 보냄(자동 보내기는 간격을 늘려 가며)
/// 분석을 기다리게 하지 않음: 모든 보내기는 따로 돌고 예외는 로그만 남김
class FieldFeedbackLiveSender {
  FieldFeedbackLiveSender({
    required FieldDebugRecorder recorder,
    required FieldFeedbackServer server,
    required FieldFeedbackOutboxStore outboxStore,
    required FieldFeedbackMetaReader metaReader,
    FieldFeedbackRetryBackoff? backoff,
  }) : _recorder = recorder,
       _metaReader = metaReader {
    _delivery = FieldFeedbackOutboxDelivery(
      server: server,
      outboxStore: outboxStore,
      isLiveSession: _isLiveSession,
      backoff: backoff,
    );
    _recorder.onLiveEvent = _onLiveEvent;
  }

  // 진행 사건을 보내는 간격 (멈춤 확인도 같은 간격)
  static const Duration progressInterval = Duration(seconds: 10);
  // 세션 시작 정보 읽기 시간 제한 (못 읽으면 빈 값으로 세션 생성)
  static const Duration metaTimeout = Duration(seconds: 5);
  static const String _logTag = 'field feedback';

  final FieldDebugRecorder _recorder;
  final FieldFeedbackMetaReader _metaReader;
  late final FieldFeedbackOutboxDelivery _delivery;
  // 분석 기록 없이 피드백만 보내는 영상의 세션 (영상 경로별 하나)
  final Map<String, FieldDebugSession> _feedbackOnlySessionByVideoPath =
      <String, FieldDebugSession>{};
  Timer? _progressTimer;

  /// 앱 시작: 지난번에 못 보낸 세션을 읽어 다시 보냄(마감 없이 끊긴 세션은 취소로 마감) + 진행 시계 시작
  /// previousExit: 직전 프로세스 종료 사유 {exitReason, rawReasonCode, exitedAt} (#281, 끊긴 세션 마감 사건에 붙임, 모르면 null)
  Future<void> start({Map<String, Object?>? previousExit}) async {
    _progressTimer ??= Timer.periodic(progressInterval, (_) => _onTick());
    for (final FieldFeedbackOutboxEntry entry
        in await _delivery.loadSavedEntries()) {
      _closeInterruptedEntry(entry, previousExit);
    }
    await flush();
  }

  /// 지난 실행에서 마감 사건 없이 끊긴 세션: 취소 사건(process_ended + 직전 종료 사유) 한 건을 붙여 다시 보냄
  /// 강제 종료·시스템 종료는 앱이 마감을 못 보내므로 다음 실행에서 대신 마감
  void _closeInterruptedEntry(
    FieldFeedbackOutboxEntry entry,
    Map<String, Object?>? previousExit,
  ) {
    const Set<String> terminalEventTypes = <String>{'finish', 'fail', 'cancel'};
    int lastElapsedMilliseconds = 0;
    for (final Map<String, Object?> event in entry.pendingEvents) {
      if (terminalEventTypes.contains(event['type'])) return;
      final Object? elapsed = event['t'];
      if (elapsed is int && elapsed > lastElapsedMilliseconds) {
        lastElapsedMilliseconds = elapsed;
      }
    }
    entry.addEvent(<String, Object?>{
      't': lastElapsedMilliseconds,
      'type': 'cancel',
      'outcome': 'abandoned',
      'reason': 'process_ended',
      'previousExit': previousExit,
      'at': DateTime.now().toIso8601String(),
    });
  }

  void dispose() {
    _progressTimer?.cancel();
    _progressTimer = null;
  }

  /// 쌓인 것 모두 바로 보내기 (차례대로, 실패해도 예외 없음, 실패 뒤 기다림 무시)
  Future<void> flush() => _delivery.flush(isForced: true);

  /// 이 프로세스의 가장 최근 분석 기록 (영상 무관, 없으면 null)
  FieldDebugSession? get latestSession => _recorder.latestSession;

  /// 묶음을 붙일 서버 세션: 이 영상의 최근 세션(없으면 새로 만듦) > 쌓인 사건 먼저 보냄 > 서버 세션 id
  Future<String> ensureServerSessionFor({
    required String videoPath,
    required String modeName,
  }) async {
    final FieldDebugSession session =
        _recorder.findRecentSession(videoPath) ??
        (_feedbackOnlySessionByVideoPath[videoPath] ??= FieldDebugSession(
          localSessionId: 'feedback-${DateTime.now().millisecondsSinceEpoch}',
          videoPath: videoPath,
          modeName: modeName,
          startedAt: DateTime.now(),
        ));
    final FieldFeedbackOutboxEntry entry = _entryOf(session);
    await _delivery.prepareOnce(
      session.localSessionId,
      () => _prepare(session),
    );
    await flush();
    // 차례 보내기가 세션을 못 만들었으면 여기서 한 번 더 시도 (실패는 그대로 던짐)
    return _delivery.createServerSession(entry);
  }

  /// 같은 영상의 분석 기록 (묶음 debug.json 용, 없으면 null)
  FieldDebugSession? findSessionFor(String videoPath) =>
      _recorder.findRecentSession(videoPath) ??
      _feedbackOnlySessionByVideoPath[videoPath];

  /// 재시도 상한으로 실패 처리된 샷: 새 세션에 start > note > fail 사건을 보냄 (분석이 아예 돌지 못한 실패를 서버에 남김)
  /// modeName: 서버가 받는 분석 방식 (quickest·fast·best, 그 밖이면 세션 생성 400)
  void reportRetryExhausted({
    required String videoPath,
    required int attemptCount,
    required String failureReasonName,
    required String modeName,
  }) {
    final DateTime now = DateTime.now();
    final FieldDebugSession session = FieldDebugSession(
      localSessionId: 'retry-exhausted-${now.millisecondsSinceEpoch}',
      videoPath: videoPath,
      modeName: modeName,
      startedAt: now,
    );
    final String errorText =
        '$failureReasonName : retry exhausted after $attemptCount attempts';
    final FieldFeedbackOutboxEntry entry = _entryOf(session);
    for (final Map<String, Object?> event in <Map<String, Object?>>[
      session.addEvent('start'),
      session.addEvent('note', <String, Object?>{'line': errorText}),
      session.addEvent('fail', <String, Object?>{
        'outcome': 'failed',
        'error': errorText,
        'reason': failureReasonName,
        'attemptCount': attemptCount,
      }),
    ]) {
      entry.addEvent(<String, Object?>{
        ...event,
        'at': session.toDeviceTime(event['t'] as int),
      });
    }
    session.finish(outcome: 'failed', error: errorText);
    _delivery.replacePreparation(session.localSessionId, _prepare(session));
    _flushWhenDue();
  }

  void _onLiveEvent(
    FieldDebugSession session,
    Map<String, Object?> liveEvent, {
    required bool isUrgent,
  }) {
    if (_delivery.isRejected(session.localSessionId)) return;
    _entryOf(session).addEvent(liveEvent);
    if (liveEvent['type'] == 'start') {
      unawaited(
        _delivery.prepareOnce(session.localSessionId, () => _prepare(session)),
      );
    }
    if (isUrgent) _flushWhenDue();
  }

  /// 10초마다: 멈춤 확인 > 진행 사건 1건 > 보내기 (실패 뒤 기다리는 중이면 보내기는 건너뜀)
  void _onTick() {
    _recorder.checkForStall();
    final FieldDebugSession? session = _recorder.currentSession;
    final Map<String, Object?>? snapshot = _recorder.captureProgressSnapshot();
    if (session == null || snapshot == null) return;
    if (!_delivery.isRejected(session.localSessionId)) {
      _entryOf(session).addEvent(<String, Object?>{
        ...snapshot,
        'at': session.toDeviceTime(snapshot['t'] as int),
      });
    }
    _flushWhenDue();
  }

  // 자동 보내기 (진행 시계·실시간 사건): 연속 실패 뒤 기다리는 중이면 건너뜀
  void _flushWhenDue() => unawaited(_delivery.flush(isForced: false));

  FieldFeedbackOutboxEntry _entryOf(FieldDebugSession session) =>
      _delivery.entryFor(session.localSessionId, session.toSessionStartJson);

  // 진행 중인 분석 세션 (보낼 사건이 없어도 목록에서 빼지 않음)
  bool _isLiveSession(String localSessionId) {
    final FieldDebugSession? current = _recorder.currentSession;
    return current != null &&
        !current.isFinished &&
        current.localSessionId == localSessionId;
  }

  /// 세션 시작 정보 채우기 (기기·앱·영상, 시간 제한 안에서 읽은 만큼)
  Future<void> _prepare(FieldDebugSession session) async {
    try {
      final List<Map<String, Object?>> meta =
          await Future.wait(<Future<Map<String, Object?>>>[
            _metaReader.readDevice(),
            _metaReader.readApp(),
            _metaReader.readVideo(session.videoPath),
          ]).timeout(metaTimeout);
      session
        ..device = meta[0]
        ..app = meta[1]
        ..videoMeta = meta[2];
    } catch (error) {
      AppLogger.warning(_logTag, 'meta read failed', error: error);
    }
    _entryOf(session).sessionStart
      ..clear()
      ..addAll(session.toSessionStartJson());
  }
}
