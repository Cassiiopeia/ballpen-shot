import 'dart:async';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_meta_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 실시간 전송 (테스트 빌드 전용): 분석 시작 시 세션 생성 > 10초마다·단계 바뀔 때 진행 사건 > 끝 사건
/// 보내기는 한 줄로 차례대로(겹치지 않음), 실패하면 앱 안 파일에 쌓아 다음 보내기 때 다시 보냄
/// 분석을 기다리게 하지 않음: 모든 보내기는 따로 돌고 예외는 로그만 남김
class FieldFeedbackLiveSender {
  FieldFeedbackLiveSender({
    required FieldDebugRecorder recorder,
    required FieldFeedbackServer server,
    required FieldFeedbackOutboxStore outboxStore,
    required FieldFeedbackMetaReader metaReader,
  }) : _recorder = recorder,
       _server = server,
       _outboxStore = outboxStore,
       _metaReader = metaReader {
    _recorder.onLiveEvent = _onLiveEvent;
  }

  // 진행 사건을 보내는 간격 (멈춤 확인도 같은 간격)
  static const Duration progressInterval = Duration(seconds: 10);
  // 세션 시작 정보 읽기 시간 제한 (못 읽으면 빈 값으로 세션 생성)
  static const Duration metaTimeout = Duration(seconds: 5);
  static const String _logTag = 'field feedback';

  final FieldDebugRecorder _recorder;
  final FieldFeedbackServer _server;
  final FieldFeedbackOutboxStore _outboxStore;
  final FieldFeedbackMetaReader _metaReader;
  // 로컬 세션 id > 보낼 거리 (끝나고 다 보낸 세션은 빠짐)
  final Map<String, FieldFeedbackOutboxEntry> _entriesByLocalId =
      <String, FieldFeedbackOutboxEntry>{};
  final Map<String, Future<void>> _preparingByLocalId =
      <String, Future<void>>{};
  // 로컬 세션 id > 서버 세션 id (다 보내 목록에서 빠진 뒤에도 묶음 업로드·재시도가 같은 세션을 씀)
  final Map<String, String> _serverSessionIdByLocalId = <String, String>{};
  // 분석 기록 없이 피드백만 보내는 영상의 세션 (영상 경로별 하나)
  final Map<String, FieldDebugSession> _feedbackOnlySessionByVideoPath =
      <String, FieldDebugSession>{};
  Future<void> _flushChain = Future<void>.value();
  // 마지막 보내기가 실패했는지 (끊김·복구 때만 로그를 남겨 앱 로그 링 버퍼를 채우지 않음)
  bool _isOffline = false;
  Timer? _progressTimer;

  /// 앱 시작: 지난번에 못 보낸 세션을 읽어 다시 보냄(마감 없이 끊긴 세션은 취소로 마감) + 진행 시계 시작
  Future<void> start() async {
    _progressTimer ??= Timer.periodic(progressInterval, (_) => _onTick());
    try {
      for (final FieldFeedbackOutboxEntry entry
          in await _outboxStore.readAll()) {
        if (_entriesByLocalId.containsKey(entry.localSessionId)) continue;
        _entriesByLocalId[entry.localSessionId] = entry;
        _closeInterruptedEntry(entry);
      }
    } catch (error) {
      AppLogger.warning(_logTag, 'outbox read failed', error: error);
    }
    await flush();
  }

  /// 지난 실행에서 마감 사건 없이 끊긴 세션: 취소 사건(process_ended) 한 건을 붙여 다시 보냄
  /// 강제 종료·시스템 종료는 앱이 마감을 못 보내므로 다음 실행에서 대신 마감
  void _closeInterruptedEntry(FieldFeedbackOutboxEntry entry) {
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
      'at': DateTime.now().toIso8601String(),
    });
  }

  void dispose() {
    _progressTimer?.cancel();
    _progressTimer = null;
  }

  /// 쌓인 것 모두 보내기 (차례대로, 실패해도 예외 없음)
  Future<void> flush() {
    final Future<void> next = _flushChain.then((_) => _flushAll());
    _flushChain = next;
    return next;
  }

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
    await (_preparingByLocalId[session.localSessionId] ??= _prepare(session));
    await flush();
    final String? serverSessionId = entry.serverSessionId;
    if (serverSessionId != null) return serverSessionId;
    // 차례 보내기가 세션을 못 만들었으면 여기서 한 번 더 시도 (실패는 그대로 던짐)
    return _rememberServerSession(
      entry,
      await _server.createSession(entry.sessionStart),
    );
  }

  /// 같은 영상의 분석 기록 (묶음 debug.json 용, 없으면 null)
  FieldDebugSession? findSessionFor(String videoPath) =>
      _recorder.findRecentSession(videoPath) ??
      _feedbackOnlySessionByVideoPath[videoPath];

  /// 재시도 상한으로 실패 처리된 샷: 새 세션에 start > note > fail 사건을 보냄 (분석이 아예 돌지 못한 실패를 서버에 남김)
  void reportRetryExhausted({
    required String videoPath,
    required int attemptCount,
    required String failureReasonName,
  }) {
    final DateTime now = DateTime.now();
    final FieldDebugSession session = FieldDebugSession(
      localSessionId: 'retry-exhausted-${now.millisecondsSinceEpoch}',
      videoPath: videoPath,
      modeName: 'unknown',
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
    _preparingByLocalId[session.localSessionId] = _prepare(session);
    unawaited(flush());
  }

  void _onLiveEvent(
    FieldDebugSession session,
    Map<String, Object?> liveEvent, {
    required bool isUrgent,
  }) {
    final FieldFeedbackOutboxEntry entry = _entryOf(session);
    entry.addEvent(liveEvent);
    if (liveEvent['type'] == 'start') {
      _preparingByLocalId[session.localSessionId] ??= _prepare(session);
    }
    if (isUrgent) unawaited(flush());
  }

  /// 10초마다: 멈춤 확인 > 진행 사건 1건 > 보내기
  void _onTick() {
    _recorder.checkForStall();
    final FieldDebugSession? session = _recorder.currentSession;
    final Map<String, Object?>? snapshot = _recorder.captureProgressSnapshot();
    if (session == null || snapshot == null) return;
    _entryOf(session).addEvent(<String, Object?>{
      ...snapshot,
      'at': session.toDeviceTime(snapshot['t'] as int),
    });
    unawaited(flush());
  }

  FieldFeedbackOutboxEntry _entryOf(FieldDebugSession session) =>
      _entriesByLocalId[session.localSessionId] ??= FieldFeedbackOutboxEntry(
        localSessionId: session.localSessionId,
        sessionStart: session.toSessionStartJson(),
        serverSessionId: _serverSessionIdByLocalId[session.localSessionId],
      );

  String _rememberServerSession(
    FieldFeedbackOutboxEntry entry,
    String serverSessionId,
  ) {
    _serverSessionIdByLocalId[entry.localSessionId] = serverSessionId;
    return entry.serverSessionId = serverSessionId;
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

  Future<void> _flushAll() async {
    for (final FieldFeedbackOutboxEntry entry
        in List<FieldFeedbackOutboxEntry>.of(_entriesByLocalId.values)) {
      await _preparingByLocalId[entry.localSessionId];
      final bool isSent = await _flushEntry(entry);
      if (!isSent) return;
    }
  }

  /// 세션 1건 보내기: 서버 세션 생성(없으면) > 쌓인 사건 > 끝난 세션이면 목록·파일에서 빼고 진행 중이면 파일 갱신
  /// 실패하면 파일에 저장하고 false (다음 보내기에서 이어서)
  Future<bool> _flushEntry(FieldFeedbackOutboxEntry entry) async {
    try {
      final String serverSessionId =
          entry.serverSessionId ??
          _rememberServerSession(
            entry,
            await _server.createSession(entry.sessionStart),
          );
      final List<Map<String, Object?>> sending = List<Map<String, Object?>>.of(
        entry.pendingEvents,
      );
      await _server.postEvents(serverSessionId, sending);
      entry.pendingEvents.removeRange(0, sending.length);
      if (_isClosed(entry)) {
        _entriesByLocalId.remove(entry.localSessionId);
        await _outboxStore.remove(entry.localSessionId);
      } else {
        // 진행 중 세션도 서버 세션 id 를 파일에 남김 (프로세스가 끊겨도 다음 실행에서 같은 세션을 마감)
        await _saveQuietly(entry);
      }
      if (_isOffline) AppLogger.info(_logTag, 'reconnected > resent');
      _isOffline = false;
      return true;
    } catch (error) {
      if (!_isOffline) {
        AppLogger.warning(
          _logTag,
          'send failed > kept for retry : events=${entry.pendingEvents.length}',
          error: error,
        );
      }
      _isOffline = true;
      await _saveQuietly(entry);
      return false;
    }
  }

  // 보낼 사건이 없고 진행 중인 분석 세션이 아님
  bool _isClosed(FieldFeedbackOutboxEntry entry) {
    final FieldDebugSession? current = _recorder.currentSession;
    final bool isLive =
        current != null &&
        !current.isFinished &&
        current.localSessionId == entry.localSessionId;
    return entry.pendingEvents.isEmpty && !isLive;
  }

  Future<void> _saveQuietly(FieldFeedbackOutboxEntry entry) async {
    try {
      await _outboxStore.save(entry);
    } catch (error) {
      AppLogger.warning(_logTag, 'outbox save failed', error: error);
    }
  }
}
