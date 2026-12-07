import 'dart:async';
import 'dart:convert';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/field_feedback/application/abnormal_exit_judge.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_report.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_meta_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 분석 실패 자동 전송 입력: 영상 경로, 분석 방식, 계기(queueJobFailed·editorAnalysisFailed·retryExhausted), 실패 사유·오류, 시도 횟수, 그때 대기열·샷 기록
typedef FieldFeedbackFailureContext = ({
  String videoPath,
  String modeName,
  String trigger,
  String failureReasonName,
  String? errorText,
  int? attemptCount,
  Map<String, Object?>? shotAnalysis,
  List<Map<String, Object?>>? queueJobs,
});

/// 자동 전송 (테스트 빌드 전용, #248): 직전 비정상 종료는 다음 실행 때, 분석 실패는 그 자리에서 진단 묶음(영상 제외)을 서버로
/// 같은 사건은 한 번만 (보낸 열쇠 기록), 못 보낸 건은 저장했다가 다음 실행에서 다시 보냄, 예외는 로그만 (앱 동작에 영향 없음)
class FieldFeedbackAutoReporter {
  FieldFeedbackAutoReporter({
    required FieldFeedbackServer server,
    required FieldFeedbackAutoReportStore store,
    required FieldFeedbackMetaReader metaReader,
    required FieldDebugSession? Function(String videoPath) findSessionFor,
    required Map<String, Object?>? Function() readLatestAnalysisSummary,
    required Map<String, Object?>? Function() readPreviousProcess,
    DateTime Function() readNow = DateTime.now,
  }) : _server = server,
       _store = store,
       _metaReader = metaReader,
       _findSessionFor = findSessionFor,
       _readLatestAnalysisSummary = readLatestAnalysisSummary,
       _readPreviousProcess = readPreviousProcess,
       _readNow = readNow;

  // 서버가 받는 분석 방식 (그 밖이면 세션 생성 400 > fallbackModeName)
  static const Set<String> acceptedModeNames = <String>{
    'quickest',
    'fast',
    'best',
  };
  static const String fallbackModeName = 'fast';
  // 한 실행에서 보내는 분석 실패 상한 (같은 영상 반복 실패로 서버 시간당 묶음 한도를 다 쓰지 않게)
  static const int maximumFailureReportsPerProcess = 10;
  // 시작 정보 읽기 시간 제한 (못 읽으면 빈 값)
  static const Duration metaTimeout = Duration(seconds: 5);
  static const String _logTag = 'field feedback auto';

  final FieldFeedbackServer _server;
  final FieldFeedbackAutoReportStore _store;
  final FieldFeedbackMetaReader _metaReader;
  final FieldDebugSession? Function(String videoPath) _findSessionFor;
  final Map<String, Object?>? Function() _readLatestAnalysisSummary;
  final Map<String, Object?>? Function() _readPreviousProcess;
  final DateTime Function() _readNow;
  // 보내는 중인 사건 열쇠 (같은 실행에서 겹쳐 보내지 않게)
  final Set<String> _deliveringEventKeys = <String>{};
  int _failureReportCount = 0;
  // 직전 종료로 보낸 사유 (iOS 크래시 진단이 늦게 오면 crash 로 한 번 더)
  String? _reportedExitReason;

  /// 앱 시작 (직전 프로세스 보고를 읽은 뒤): 못 보낸 건 다시 보내기 > 직전 종료가 비정상이면 보내기
  Future<void> start() async {
    await retryPending();
    await reportPreviousExitIfAbnormal();
  }

  /// 저장된 못 보낸 건 차례대로 다시 보내기 (이미 보낸 열쇠는 지움)
  Future<void> retryPending() async {
    try {
      for (final FieldFeedbackAutoReport report in await _store.readPending()) {
        await _deliver(report);
      }
    } catch (error) {
      AppLogger.warning(_logTag, 'pending retry failed', error: error);
    }
  }

  /// 직전 종료 판정 > 비정상이면 묶음 1건 (같은 직전 프로세스는 한 번, 늦게 온 크래시 진단만 한 번 더)
  Future<void> reportPreviousExitIfAbnormal() async {
    final Map<String, Object?>? previousProcess = _readPreviousProcess();
    if (previousProcess == null) return;
    final String? reason = AbnormalExitJudge.findAbnormalReason(
      previousProcess,
    );
    if (reason == null || reason == _reportedExitReason) return;
    if (_reportedExitReason != null && reason != 'crash') return;
    _reportedExitReason = reason;
    final String fingerprint = AbnormalExitJudge.fingerprintOf(previousProcess);
    final Object? lastAnalysis = previousProcess['lastAnalysis'];
    final Object? lastModeName = lastAnalysis is Map
        ? lastAnalysis['mode']
        : null;
    await _deliver(
      await _buildReport(
        kind: FieldFeedbackAutoReportKind.crash,
        eventKey: 'crash:$fingerprint:$reason',
        modeName: lastModeName is String ? lastModeName : fallbackModeName,
        videoPath: null,
        memo: 'auto report : previous exit $reason',
        session: null,
        autoReport: <String, Object?>{
          'reason': reason,
          'trigger': 'nextLaunch',
          'fingerprint': fingerprint,
        },
      ),
    );
  }

  /// 분석 실패 > 그 자리에서 묶음 1건 (분석 기록 전체·직전 프로세스·대기열 상태 포함, 실행당 상한)
  Future<void> reportAnalysisFailure(
    FieldFeedbackFailureContext failure,
  ) async {
    if (_failureReportCount >= maximumFailureReportsPerProcess) return;
    _failureReportCount++;
    final FieldDebugSession? session = _findSessionFor(failure.videoPath);
    final String eventId =
        session?.localSessionId ??
        '${failure.trigger}-${_readNow().millisecondsSinceEpoch}';
    await _deliver(
      await _buildReport(
        kind: FieldFeedbackAutoReportKind.failure,
        eventKey: 'failure:$eventId:${failure.trigger}',
        modeName: failure.modeName,
        videoPath: failure.videoPath,
        memo:
            'auto report : analysis failed ${failure.failureReasonName}'
            ' (${failure.trigger})',
        session: session,
        autoReport: <String, Object?>{
          'reason': failure.failureReasonName,
          'trigger': failure.trigger,
          'error': failure.errorText,
          'attemptCount': failure.attemptCount,
          'shotAnalysis': failure.shotAnalysis,
          'queueJobs': failure.queueJobs,
        },
      ),
    );
  }

  /// 묶음 만들기: 시작 정보(기기·앱·영상) + debug.json(autoReport 포함) + note.json(자동 전송 한 줄)
  Future<FieldFeedbackAutoReport> _buildReport({
    required FieldFeedbackAutoReportKind kind,
    required String eventKey,
    required String modeName,
    required String? videoPath,
    required String memo,
    required FieldDebugSession? session,
    required Map<String, Object?> autoReport,
  }) async {
    final DateTime now = _readNow();
    final bool isModeAccepted = acceptedModeNames.contains(modeName);
    return FieldFeedbackAutoReport(
      kind: kind,
      eventKey: eventKey,
      sessionStart: <String, Object?>{
        ...await _readSessionMeta(videoPath),
        'mode': isModeAccepted ? modeName : fallbackModeName,
        'kind': kind.serverKindName,
        'local_session_id': 'auto-${now.millisecondsSinceEpoch}',
        'started_at': now.toIso8601String(),
      },
      debugJson: FieldFeedbackBundleBuilder.buildDebugJson(
        session: session,
        editorResult: null,
        createdAt: now,
        analysisJudgement: videoPath == null
            ? null
            : AnalysisJudgementLog.findLatestFor(videoPath)?.toJson(),
        previousProcess: _readPreviousProcess(),
        lastAnalysis: _readLatestAnalysisSummary(),
        autoReport: <String, Object?>{
          'kind': kind.serverKindName,
          'eventKey': eventKey,
          'isModeFallback': !isModeAccepted,
          ...autoReport,
        },
      ),
      noteJson: <String, Object?>{
        'memo': memo,
        'points': const <Object?>[],
        'autoReportKind': kind.serverKindName,
      },
      createdAt: now,
    );
  }

  /// 세션 시작 정보 3개 (기기·앱·영상, 시간 제한 안에서 읽은 만큼, 영상 없으면 빈 값)
  Future<Map<String, Object?>> _readSessionMeta(String? videoPath) async {
    try {
      final List<Map<String, Object?>> meta =
          await Future.wait(<Future<Map<String, Object?>>>[
            _metaReader.readDevice(),
            _metaReader.readApp(),
            if (videoPath != null) _metaReader.readVideo(videoPath),
          ]).timeout(metaTimeout);
      return <String, Object?>{
        'device': meta[0],
        'app': meta[1],
        'video_meta': meta.length > 2 ? meta[2] : const <String, Object?>{},
      };
    } catch (error) {
      AppLogger.warning(_logTag, 'meta read failed', error: error);
      return const <String, Object?>{};
    }
  }

  /// 보내기: 이미 보낸 열쇠면 저장분만 지움 > 저장(보내다 꺼져도 다음 실행에서 다시) > 세션 생성 > 묶음(영상 없음) > 보낸 열쇠 기록
  Future<void> _deliver(FieldFeedbackAutoReport report) async {
    if (!_deliveringEventKeys.add(report.eventKey)) return;
    try {
      if ((await _store.readSentEventKeys()).contains(report.eventKey)) {
        await _store.removePending(report.eventKey);
        return;
      }
      await _store.savePending(report);
      final String sessionId = await _server.createSession(report.sessionStart);
      final FieldFeedbackBundleReceipt receipt = await _server
          .uploadBundle(sessionId, (
            videoPath: null,
            debugJsonBytes: utf8.encode(jsonEncode(report.debugJson)),
            noteJsonBytes: utf8.encode(jsonEncode(report.noteJson)),
          ), onProgress: (_) {});
      await _store.addSentEventKey(report.eventKey);
      await _store.removePending(report.eventKey);
      AppLogger.info(
        _logTag,
        'sent : kind=${report.kind.serverKindName} issue=${receipt.issueStatus}',
      );
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'send failed > retry next launch : kind=${report.kind.serverKindName}',
        error: error,
      );
    } finally {
      _deliveringEventKeys.remove(report.eventKey);
    }
  }
}
