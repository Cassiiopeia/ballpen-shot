import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/app_log_persister.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_reporter.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_overrides.dart';
import 'package:ballpen_shot/features/field_feedback/application/last_analysis_persister.dart';
import 'package:ballpen_shot/features/field_feedback/application/previous_process_report.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/file_field_feedback_auto_report_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/file_field_feedback_outbox_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/http_field_feedback_server.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/platform_ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/features/field_feedback/data/platform_field_feedback_meta_reader.dart';

/// 현장 피드백 설정 (main 이 빌드 상수에서 넘김): 서버 주소, 토큰, 빌드 커밋, 빌드 종류 이름
typedef FieldFeedbackConfig = ({
  String serverUrl,
  String token,
  String commitSha,
  String flavorName,
});

// iOS 크래시 진단(MetricKit)이 늦게 오는 만큼 기다렸다 직전 종료를 다시 판정하는 시간 (#224, #248)
const Duration _iosCrashDiagnosticRecheckDelay = Duration(seconds: 30);

/// 현장 피드백 조립 (테스트 빌드에서 main 이 한 번 부름): 기록기를 분석 계측에 연결 > 앱 상태 전환 기록 > 앱 로그·최근 분석 요약 파일 저장, 직전 프로세스 보고 > 못 보낸 세션 다시 보내기
/// > 직전 비정상 종료·분석 실패 자동 전송 (#248) > provider 교체 목록 (분석 소스를 만들 때 세션 시작, 피드백 시트가 쓸 전송기·서버, 실패 알림)
List<Override> installFieldFeedback(FieldFeedbackConfig config) {
  final FieldDebugRecorder recorder = FieldDebugRecorder();
  final HttpFieldFeedbackServer server = HttpFieldFeedbackServer(
    baseUrl: config.serverUrl,
    token: config.token,
  );
  final PlatformFieldFeedbackMetaReader metaReader =
      PlatformFieldFeedbackMetaReader(
        commitSha: config.commitSha,
        flavorName: config.flavorName,
      );
  final FieldFeedbackLiveSender sender = FieldFeedbackLiveSender(
    recorder: recorder,
    server: server,
    outboxStore: FileFieldFeedbackOutboxStore(
      resolveSupportDirectory: getApplicationSupportDirectory,
    ),
    metaReader: metaReader,
  );
  AnalysisTrace.listener = recorder;
  // 메모리 예산 등급·경고 기록 (#223, 테스트 빌드 전용 연결)
  MemoryBudgetController.shared.onRecordChanged = recorder.recordMemoryBudget;
  final AppLogFileStore appLogStore = AppLogFileStore(
    resolveSupportDirectory: getApplicationSupportDirectory,
  );
  final AppLogPersister appLogPersister = AppLogPersister(appLogStore);
  final LastAnalysisFileStore lastAnalysisStore = LastAnalysisFileStore(
    resolveSupportDirectory: getApplicationSupportDirectory,
  );
  final LastAnalysisPersister lastAnalysisPersister = LastAnalysisPersister(
    store: lastAnalysisStore,
    readLatestSession: () => recorder.latestSession,
  );
  final PreviousProcessReport previousProcessReport =
      _createPreviousProcessReport(appLogStore, lastAnalysisStore);
  bool isPreviousProcessLoaded = false;
  final FieldFeedbackAutoReporter autoReporter = FieldFeedbackAutoReporter(
    server: server,
    store: FileFieldFeedbackAutoReportStore(
      resolveSupportDirectory: getApplicationSupportDirectory,
    ),
    metaReader: metaReader,
    findSessionFor: sender.findSessionFor,
    readLatestAnalysisSummary: () =>
        sender.latestSession?.toLastAnalysisJson(savedAt: DateTime.now()),
    // 읽기 전(앱 시작 직후 실패)은 빈 값 대신 null
    readPreviousProcess: () =>
        isPreviousProcessLoaded ? previousProcessReport.toJson() : null,
  );
  _flushOnBackground(recorder, appLogPersister, lastAnalysisPersister);
  // 직전 로그·분석 요약을 넘겨받은 뒤에 지금 것 저장 시작 (덮어쓰기 전에), 끊긴 세션 마감에 직전 종료 사유를 붙이려고 전송도 그 뒤 (#281)
  unawaited(
    previousProcessReport.load().whenComplete(() {
      unawaited(
        sender.start(previousExit: previousProcessReport.toExitSummaryJson()),
      );
      appLogPersister.start();
      lastAnalysisPersister.start();
      isPreviousProcessLoaded = true;
      unawaited(autoReporter.start());
      _recheckIosCrashDiagnostics(previousProcessReport, autoReporter);
    }),
  );
  return buildFieldFeedbackOverrides(
    recorder: recorder,
    server: server,
    sender: sender,
    autoReporter: autoReporter,
    previousProcessReport: previousProcessReport,
  );
}

PreviousProcessReport _createPreviousProcessReport(
  AppLogFileStore appLogStore,
  LastAnalysisFileStore lastAnalysisStore,
) => PreviousProcessReport(
  exitReader: const PlatformPreviousProcessExitReader(),
  logStore: appLogStore,
  lastAnalysisStore: lastAnalysisStore,
  iosDiagnosticsReader: Platform.isIOS
      ? const PlatformIosExitDiagnosticsReader()
      : null,
);

/// 앱 상태 전환 기록 > 백그라운드로 가면 로그·분석 요약 바로 저장
void _flushOnBackground(
  FieldDebugRecorder recorder,
  AppLogPersister appLogPersister,
  LastAnalysisPersister lastAnalysisPersister,
) {
  // 앱 수명 동안 유지 (해제하지 않음)
  AppLifecycleListener(
    onStateChange: (AppLifecycleState state) {
      recorder.recordLifecycle(state.name);
      // 백그라운드로 가면 곧 종료될 수 있어 바로 저장
      if (state != AppLifecycleState.resumed) {
        unawaited(appLogPersister.flushNow());
        unawaited(lastAnalysisPersister.flushNow());
      }
    },
  );
}

/// iOS 는 늦게 온 크래시 진단으로 직전 종료를 한 번 더 판정
void _recheckIosCrashDiagnostics(
  PreviousProcessReport previousProcessReport,
  FieldFeedbackAutoReporter autoReporter,
) {
  if (!Platform.isIOS) return;
  Timer(_iosCrashDiagnosticRecheckDelay, () async {
    await previousProcessReport.refreshIosDiagnostics();
    await autoReporter.reportPreviousExitIfAbnormal();
  });
}
