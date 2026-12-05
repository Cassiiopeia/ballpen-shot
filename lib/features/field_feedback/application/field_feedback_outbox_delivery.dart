import 'dart:async';
import 'dart:math' as math;

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_send_policy.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 보낼 거리 배달 (테스트 빌드 전용): 세션별 보낼 거리 보관, 차례대로 보내기, 실패 처리·파일 저장
/// 보내기 1회: 세션마다 서버 세션 생성(없으면) > 사건 나눠 보내기 > 끝난 세션은 목록·파일에서 뺌
/// 실패: 나중에 다시(간격을 늘려 가며)면 멈춤, 다시 보내도 같은 거절은 그 세션·사건만 버리고 다음 세션으로
class FieldFeedbackOutboxDelivery {
  FieldFeedbackOutboxDelivery({
    required FieldFeedbackServer server,
    required FieldFeedbackOutboxStore outboxStore,
    required bool Function(String localSessionId) isLiveSession,
    FieldFeedbackRetryBackoff? backoff,
  }) : _server = server,
       _outboxStore = outboxStore,
       _isLiveSession = isLiveSession,
       _backoff = backoff ?? FieldFeedbackRetryBackoff();

  // 사건 한 번에 보내는 최대 수 (서버 한도 1000줄·1MB 아래, 오래 끊겼다 다시 보낼 때)
  static const int maximumEventsPerRequest = 200;
  static const String _logTag = 'field feedback';

  final FieldFeedbackServer _server;
  final FieldFeedbackOutboxStore _outboxStore;
  // 지금 진행 중인 분석 세션인지 (보낼 사건이 없어도 목록에서 빼지 않음)
  final bool Function(String localSessionId) _isLiveSession;
  final FieldFeedbackRetryBackoff _backoff;
  // 로컬 세션 id > 보낼 거리 (끝나고 다 보낸 세션은 빠짐)
  final Map<String, FieldFeedbackOutboxEntry> _entriesByLocalId =
      <String, FieldFeedbackOutboxEntry>{};
  // 로컬 세션 id > 세션 시작 정보 채우기 (보내기 전에 기다림)
  final Map<String, Future<void>> _preparingByLocalId =
      <String, Future<void>>{};
  // 로컬 세션 id > 서버 세션 id (다 보내 목록에서 빠진 뒤에도 묶음 업로드·재시도가 같은 세션을 씀)
  final Map<String, String> _serverSessionIdByLocalId = <String, String>{};
  // 서버가 생성을 거절해 버린 세션 (뒤따르는 사건도 받지 않음)
  final Set<String> _rejectedLocalSessionIds = <String>{};
  Future<void> _flushChain = Future<void>.value();
  // 마지막 보내기가 실패했는지 (끊김·복구 때만 로그를 남겨 앱 로그 링 버퍼를 채우지 않음)
  bool _isOffline = false;

  /// 지난 실행에서 못 보낸 세션 읽기 > 처음 보는 것만 목록에 넣고 돌려줌
  Future<List<FieldFeedbackOutboxEntry>> loadSavedEntries() async {
    final List<FieldFeedbackOutboxEntry> loadedEntries =
        <FieldFeedbackOutboxEntry>[];
    try {
      for (final FieldFeedbackOutboxEntry entry
          in await _outboxStore.readAll()) {
        if (_entriesByLocalId.containsKey(entry.localSessionId)) continue;
        _entriesByLocalId[entry.localSessionId] = entry;
        loadedEntries.add(entry);
      }
    } catch (error) {
      AppLogger.warning(_logTag, 'outbox read failed', error: error);
    }
    return loadedEntries;
  }

  bool isRejected(String localSessionId) =>
      _rejectedLocalSessionIds.contains(localSessionId);

  /// 세션의 보낼 거리 (없으면 시작 정보로 새로 만듦)
  FieldFeedbackOutboxEntry entryFor(
    String localSessionId,
    Map<String, Object?> Function() buildSessionStart,
  ) => _entriesByLocalId[localSessionId] ??= FieldFeedbackOutboxEntry(
    localSessionId: localSessionId,
    sessionStart: buildSessionStart(),
    serverSessionId: _serverSessionIdByLocalId[localSessionId],
  );

  /// 시작 정보 채우기 등록 (이미 있으면 그대로) > 그 작업
  Future<void> prepareOnce(
    String localSessionId,
    Future<void> Function() prepare,
  ) => _preparingByLocalId[localSessionId] ??= prepare();

  void replacePreparation(String localSessionId, Future<void> preparation) =>
      _preparingByLocalId[localSessionId] = preparation;

  /// 서버 세션 바로 만들기 (차례 보내기가 못 만들었을 때, 실패는 그대로 던짐)
  Future<String> createServerSession(FieldFeedbackOutboxEntry entry) async =>
      entry.serverSessionId ??
      _rememberServerSession(
        entry,
        await _server.createSession(entry.sessionStart),
      );

  /// 쌓인 것 모두 보내기 (차례대로, 실패해도 예외 없음)
  /// isForced false: 연속 실패 뒤 기다리는 중이면 건너뜀 (진행 시계·실시간 사건의 자동 보내기)
  Future<void> flush({required bool isForced}) {
    final Future<void> next = _flushChain.then((_) {
      if (isForced || _backoff.isAttemptDue) return _flushAll();
    });
    _flushChain = next;
    return next;
  }

  Future<void> _flushAll() async {
    for (final FieldFeedbackOutboxEntry entry
        in List<FieldFeedbackOutboxEntry>.of(_entriesByLocalId.values)) {
      await _preparingByLocalId[entry.localSessionId];
      final bool shouldContinue = await _flushEntry(entry);
      if (!shouldContinue) return;
    }
  }

  /// 세션 1건 보내기 > 끝난 세션이면 목록·파일에서 빼고 진행 중이면 파일 갱신 > 다음 세션을 이어 보낼지
  Future<bool> _flushEntry(FieldFeedbackOutboxEntry entry) async {
    try {
      await _sendPending(entry);
      if (entry.pendingEvents.isEmpty &&
          !_isLiveSession(entry.localSessionId)) {
        _entriesByLocalId.remove(entry.localSessionId);
        await _outboxStore.remove(entry.localSessionId);
      } else {
        // 진행 중 세션도 서버 세션 id 를 파일에 남김 (프로세스가 끊겨도 다음 실행에서 같은 세션을 마감)
        await _saveQuietly(entry);
      }
      if (_isOffline) AppLogger.info(_logTag, 'reconnected > resent');
      _isOffline = false;
      _backoff.recordSuccess();
      return true;
    } catch (error) {
      return _handleFailure(entry, error);
    }
  }

  Future<void> _sendPending(FieldFeedbackOutboxEntry entry) async {
    final String serverSessionId = await createServerSession(entry);
    while (entry.pendingEvents.isNotEmpty) {
      final List<Map<String, Object?>> sending = entry.pendingEvents
          .take(maximumEventsPerRequest)
          .toList();
      await _server.postEvents(serverSessionId, sending);
      entry.pendingEvents.removeRange(0, sending.length);
    }
  }

  /// 실패 1건 처리 (FieldFeedbackSendPolicy 판정) > 다음 세션을 이어 보낼지 (나중에 다시만 false)
  Future<bool> _handleFailure(
    FieldFeedbackOutboxEntry entry,
    Object error,
  ) async {
    final String pendingSummary = 'events=${entry.pendingEvents.length}';
    switch (FieldFeedbackSendPolicy.actionFor(error)) {
      case FieldFeedbackFailureAction.retryLater:
        if (!_isOffline) {
          AppLogger.warning(
            _logTag,
            'send failed > kept for retry : $pendingSummary',
            error: error,
          );
        }
        _isOffline = true;
        _backoff.recordFailure();
        await _saveQuietly(entry);
        return false;
      case FieldFeedbackFailureAction.dropEntry:
        AppLogger.warning(
          _logTag,
          'session rejected > dropped : $pendingSummary',
          error: error,
        );
        _rejectedLocalSessionIds.add(entry.localSessionId);
        _entriesByLocalId.remove(entry.localSessionId);
        await _removeQuietly(entry.localSessionId);
      case FieldFeedbackFailureAction.recreateServerSession:
        AppLogger.warning(
          _logTag,
          'server session missing > recreate : $pendingSummary',
          error: error,
        );
        _serverSessionIdByLocalId.remove(entry.localSessionId);
        entry.serverSessionId = null;
        await _saveQuietly(entry);
      case FieldFeedbackFailureAction.dropSentEvents:
        final int droppedCount = math.min(
          maximumEventsPerRequest,
          entry.pendingEvents.length,
        );
        AppLogger.warning(
          _logTag,
          'events rejected > dropped : count=$droppedCount',
          error: error,
        );
        entry.pendingEvents.removeRange(0, droppedCount);
        await _saveQuietly(entry);
    }
    return true;
  }

  String _rememberServerSession(
    FieldFeedbackOutboxEntry entry,
    String serverSessionId,
  ) {
    _serverSessionIdByLocalId[entry.localSessionId] = serverSessionId;
    return entry.serverSessionId = serverSessionId;
  }

  Future<void> _saveQuietly(FieldFeedbackOutboxEntry entry) async {
    try {
      await _outboxStore.save(entry);
    } catch (error) {
      AppLogger.warning(_logTag, 'outbox save failed', error: error);
    }
  }

  Future<void> _removeQuietly(String localSessionId) async {
    try {
      await _outboxStore.remove(localSessionId);
    } catch (error) {
      AppLogger.warning(_logTag, 'outbox remove failed', error: error);
    }
  }
}
