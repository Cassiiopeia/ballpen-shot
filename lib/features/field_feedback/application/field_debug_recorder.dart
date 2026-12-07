import 'dart:math' as math;

import 'package:ballpen_shot/core/lifecycle/app_foreground_state.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_event_fields.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recent_sessions.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';

/// 현장 디버그 기록기 (테스트 빌드 전용): 분석 계측 사건을 지금 세션에 모으고, 작은 실시간 사건을 내보냄
/// 단계 시작·끝, 진행 신호 전부, 작업 시간, 메모 줄, 앱 상태 전환, 앱 밖 이어 가기 바뀜, 30초 이상 진행 없음(stall), 끝 결과(실패면 앱 상태·디코더 메모 포함)
/// 분석 결과는 바꾸지 않음 (기록만)
class FieldDebugRecorder implements AnalysisTraceListener {
  FieldDebugRecorder({
    FieldDebugLiveEventSink? onLiveEvent,
    DateTime Function() readNow = DateTime.now,
    AppLifecycleSnapshot Function() readAppState = readAppLifecycleSnapshot,
  }) : _onLiveEvent = onLiveEvent,
       _readNow = readNow,
       _readAppState = readAppState;

  // 진행 신호가 이 시간 이상 없으면 멈춤 사건 (같은 멈춤은 한 번만)
  static const int stallThresholdMilliseconds = 30000;

  FieldDebugLiveEventSink? _onLiveEvent;
  final DateTime Function() _readNow;
  final AppLifecycleSnapshot Function() _readAppState;
  final FieldDebugRecentSessions _recentSessions = FieldDebugRecentSessions();
  final List<String> _openStageNames = <String>[];
  final Set<String> _seenStageNames = <String>{};
  FieldDebugSession? _currentSession;
  // 최근 앱 밖 이어 가기 {mode, reason} (분석 전에 바뀐 값도 다음 세션 시작에 붙임, 모르면 null)
  Map<String, Object?>? _latestContinuation;
  AnalysisTraceProgress? _lastProgress;
  int _lastProgressElapsedMilliseconds = 0;
  bool _isStallReported = false;
  int _sessionSequence = 0;

  set onLiveEvent(FieldDebugLiveEventSink? sink) => _onLiveEvent = sink;

  /// 진행 중인 세션 (없으면 null)
  FieldDebugSession? get currentSession => _currentSession;

  /// 분석 시작: 끝나지 않은 이전 세션은 abandoned 로 닫고 새 세션 (최근 앱 밖 이어 가기를 start 사건에 붙임)
  FieldDebugSession beginAnalysis({
    required String videoPath,
    required String modeName,
  }) {
    final FieldDebugSession? previous = _currentSession;
    if (previous != null && !previous.isFinished) {
      previous.finish(outcome: 'abandoned');
      _emit(
        previous,
        previous.addEvent('cancel', <String, Object?>{'reason': 'abandoned'}),
        isUrgent: true,
      );
    }
    final DateTime startedAt = _readNow();
    final FieldDebugSession session = FieldDebugSession(
      localSessionId:
          '${startedAt.millisecondsSinceEpoch}-${++_sessionSequence}-${math.Random().nextInt(1 << 30)}',
      videoPath: videoPath,
      modeName: modeName,
      startedAt: startedAt,
    );
    _currentSession = session..continuation = _latestContinuation;
    _openStageNames.clear();
    _seenStageNames.clear();
    _lastProgress = null;
    _lastProgressElapsedMilliseconds = 0;
    _isStallReported = false;
    _recentSessions.add(session);
    _emit(
      session,
      session.addEvent('start', <String, Object?>{
        'continuation': _latestContinuation,
      }),
      isUrgent: true,
    );
    return session;
  }

  /// 가장 최근에 시작한 세션 (영상 무관, 없으면 null)
  FieldDebugSession? get latestSession => _recentSessions.latest;

  /// 같은 영상의 최근 세션 (없으면 null)
  FieldDebugSession? findRecentSession(String videoPath) =>
      _recentSessions.findByVideoPath(videoPath);

  @override
  void onStageStarted(String stageName) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    _openStageNames.add(stageName);
    final Map<String, Object?> event = session.addEvent(
      'stage_start',
      <String, Object?>{'stage': stageName},
    );
    // 처음 보는 단계만 실시간으로 (묶음마다 반복되는 단계는 기록만)
    if (_seenStageNames.add(stageName)) _emit(session, event, isUrgent: true);
  }

  @override
  void onStageFinished(String stageName, int elapsedMilliseconds) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    _openStageNames.remove(stageName);
    session.addStageSpan(stageName, elapsedMilliseconds);
    session.addEvent('stage_end', <String, Object?>{
      'stage': stageName,
      'ms': elapsedMilliseconds,
    });
  }

  @override
  void onProgress(AnalysisTraceProgress progress) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    final AnalysisTraceProgress? previous = _lastProgress;
    _lastProgress = progress;
    _lastProgressElapsedMilliseconds = session.elapsedMilliseconds;
    _isStallReported = false;
    final Map<String, Object?> event = session.addEvent(
      'progress',
      FieldDebugEventFields.describeProgress(progress),
    );
    if (previous == null || previous.stageName != progress.stageName) {
      _emit(session, event, isUrgent: true);
    }
  }

  @override
  void onWorkTimed(String workName, int elapsedMicroseconds, int itemCount) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.metrics.addWork(
      workName: workName,
      stageName: _currentStageName,
      elapsedMicroseconds: elapsedMicroseconds,
      itemCount: itemCount,
      sessionElapsedMilliseconds: session.elapsedMilliseconds,
    );
  }

  @override
  void onCounted(String counterName, int amount) =>
      _activeSession?.metrics.addCount(counterName, amount);

  @override
  void onNoted(String line) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.addNote(line);
    _emit(
      session,
      session.addEvent('note', <String, Object?>{'line': line}),
      isUrgent: false,
    );
  }

  @override
  void onAnalysisFinished(AnalysisTraceOutcome outcome) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.finish(
      outcome: outcome.outcome,
      summaryLines: outcome.summaryLines,
      error: outcome.error,
      stackTrace: outcome.stackTrace,
      analysisResult: switch (outcome.analysisResult) {
        final AutoTrackResult analysisResult => analysisResult,
        _ => null,
      },
      appState: outcome.outcome == 'failed' ? _readAppState() : null,
    );
    _emit(
      session,
      session.addEvent(
        FieldDebugEventFields.finishEventTypeOf(outcome.outcome),
        <String, Object?>{
          'outcome': outcome.outcome,
          'error': session.errorText,
          'stackTrace': session.stackTraceText,
          'summaryLines': outcome.summaryLines,
          'stageMilliseconds': session.stageMilliseconds,
          'metrics': session.metrics.toSummaryJson(),
          ...session.failureDiagnosticsJson,
        },
      ),
      isUrgent: true,
    );
  }

  /// 앱 상태 전환 (resumed, inactive, paused, hidden, detached): 분석 중일 때만 기록, 마지막 상태는 세션에 보관
  void recordLifecycle(String stateName) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.lastLifecycleStateName = stateName;
    _emit(
      session,
      session.addEvent(
        FieldDebugEventFields.lifecycleEventTypeOf(stateName),
        <String, Object?>{'state': stateName},
      ),
      isUrgent: true,
    );
  }

  /// 앱 밖 이어 가기 바뀜 (#281): 최근 값 보관 > 분석 중이면 세션에 남기고 continuation 사건
  void recordContinuation({
    required String modeName,
    String? unavailableReason,
  }) {
    final Map<String, Object?> continuation =
        FieldDebugEventFields.describeContinuation(modeName, unavailableReason);
    _latestContinuation = continuation;
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.continuation = continuation;
    _emit(
      session,
      session.addEvent('continuation', continuation),
      isUrgent: true,
    );
  }

  /// 메모리 예산 기록 갱신 (#223): 선택 등급·예산·경고 횟수·등급 변경 이력, 분석 중일 때만
  void recordMemoryBudget(Map<String, Object?> recordJson) {
    final FieldDebugSession? session = _activeSession;
    if (session == null) return;
    session.memoryBudget = recordJson;
    _emit(
      session,
      session.addEvent('memory_budget', <String, Object?>{
        'tier': recordJson['currentTier'],
        'memoryWarningCount': recordJson['memoryWarningCount'],
      }),
      isUrgent: false,
    );
  }

  /// 멈춤 확인: 마지막 진행 신호 뒤 30초 이상이면 stall 사건 한 번 (atElapsedMilliseconds: 시험용 시각)
  void checkForStall([int? atElapsedMilliseconds]) {
    final FieldDebugSession? session = _activeSession;
    if (session == null || _isStallReported) return;
    final int now = atElapsedMilliseconds ?? session.elapsedMilliseconds;
    final int silentMilliseconds = now - _lastProgressElapsedMilliseconds;
    if (silentMilliseconds < stallThresholdMilliseconds) return;
    _isStallReported = true;
    final AnalysisTraceProgress? progress = _lastProgress;
    final Map<String, Object?> stallEvent = session
        .addEvent('stall', <String, Object?>{
          'silentMs': silentMilliseconds,
          'openStages': List<String>.of(_openStageNames),
          if (progress != null)
            ...FieldDebugEventFields.describeProgress(progress),
        });
    session.stalls.add(stallEvent);
    _emit(session, stallEvent, isUrgent: true);
  }

  /// 실시간 진행 사건 (10초마다 보냄): 마지막 진행 신호 + 열린 단계
  Map<String, Object?>? captureProgressSnapshot() {
    final FieldDebugSession? session = _activeSession;
    final AnalysisTraceProgress? progress = _lastProgress;
    if (session == null) return null;
    return <String, Object?>{
      't': session.elapsedMilliseconds,
      'type': 'progress',
      'snapshot': true,
      'openStages': List<String>.of(_openStageNames),
      if (progress != null) ...FieldDebugEventFields.describeProgress(progress),
    };
  }

  FieldDebugSession? get _activeSession {
    final FieldDebugSession? session = _currentSession;
    return session == null || session.isFinished ? null : session;
  }

  // 작업이 속한 단계: 가장 안쪽 열린 단계, 없으면 진행 신호의 단계
  String get _currentStageName => _openStageNames.isNotEmpty
      ? _openStageNames.last
      : _lastProgress?.stageName ?? 'unknown';

  void _emit(
    FieldDebugSession session,
    Map<String, Object?> liveEvent, {
    required bool isUrgent,
  }) {
    final FieldDebugLiveEventSink? sink = _onLiveEvent;
    if (sink == null) return;
    // 실시간 사건에만 기기 시각을 붙임 (기록용 사건은 t 만)
    final Object? elapsed = liveEvent['t'];
    sink(session, <String, Object?>{
      ...liveEvent,
      if (elapsed is int) 'at': session.toDeviceTime(elapsed),
    }, isUrgent: isUrgent);
  }
}
