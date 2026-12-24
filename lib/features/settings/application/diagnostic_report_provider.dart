import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:ballpen_shot/core/config/mobile_platform.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/core/process_exit/analysis_trace_file_store.dart';
import 'package:ballpen_shot/core/process_exit/interrupted_analysis_record.dart';
import 'package:ballpen_shot/core/process_exit/ios_previous_exit_estimator.dart';
import 'package:ballpen_shot/core/process_exit/platform_ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash_providers.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report.dart';

// 진단에 넣는 최근 분석 수, 최근 로그 줄 수 (메일 주소 길이 한계 고려)
const int diagnosticAnalysisCount = 3;
const int diagnosticLogLineCount = 30;

/// 앱 버전 "0.7.1 (18)", 읽지 못하면 unknown
final appVersionProvider = FutureProvider<String>((Ref ref) async {
  try {
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return LogValueSanitizer.sanitize(
      '${packageInfo.version} (${packageInfo.buildNumber})',
    );
  } catch (error) {
    AppLogger.warning(
      'app version',
      'read failed : reason=${FailureReasonClassifier.classify(error).name}',
      error: error,
    );
    return 'unknown';
  }
});

/// 기기·OS 설명 (모델명은 수집하지 않음)
final deviceDescriptionProvider = Provider<String>((Ref ref) {
  if (kIsWeb) return 'web';
  return LogValueSanitizer.sanitize(
    '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
  );
});

/// 의견 보내기 진단 정보: 열 때마다 최신 값으로 새로 만듦
/// 크래시 보고에서 보내기를 고른 직전 크래시가 있으면 그 기록도 붙임
final diagnosticReportProvider = FutureProvider.autoDispose<DiagnosticReport>((
  Ref ref,
) async {
  final PreviousRunCrash? previousCrash = ref.watch(
    previousRunCrashForReportProvider,
  );
  return DiagnosticReport(
    appVersion: await ref.watch(appVersionProvider.future),
    deviceDescription: ref.watch(deviceDescriptionProvider),
    analysisSummaries: DiagnosticSummaryLog.recentSummaries(
      maximumCount: diagnosticAnalysisCount,
    ),
    logLines: AppLogger.recentLines(maximumCount: diagnosticLogLineCount),
    previousCrashText: previousCrash?.toReportText(),
    interruptedAnalysisText: await _readInterruptedAnalysisText(ref),
  );
});

/// 마지막으로 끊긴 분석 기록 + 지금까지 받은 앱 종료 횟수 (기록이 없으면 null)
Future<String?> _readInterruptedAnalysisText(Ref ref) async {
  if (!isMobilePlatform) return null;
  final InterruptedAnalysisRecord? record = InterruptedAnalysisRecord.decode(
    await ref.read(analysisTraceFileStoreProvider).readInterruptedRecord(),
  );
  if (record == null) return null;
  final Map<Object?, Object?>? diagnostics = Platform.isIOS
      ? await const PlatformIosExitDiagnosticsReader().read()
      : null;
  return record.toReportText(
    InterruptedAnalysisRecord.readTotals(
      diagnostics?[IosPreviousExitEstimator.appExitMetricKey],
    ),
  );
}
