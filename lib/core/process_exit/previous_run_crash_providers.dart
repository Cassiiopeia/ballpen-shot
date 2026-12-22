import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/platform_ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash_detector.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_persister.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_store.dart';

const String _logTag = 'previous run crash';

final previousRunLogStoreProvider = Provider<PreviousRunLogStore>(
  (Ref ref) => PreviousRunLogStore(
    resolveSupportDirectory: getApplicationSupportDirectory,
  ),
);

/// 직전 실행 크래시 (앱 실행당 한 번, 크래시가 아니면 null): 직전 로그 넘겨받기 > 지금 로그 저장 시작
/// 모바일(Android·iOS)에서만 동작, 그 밖(웹·데스크톱 시험)은 파일·채널을 건드리지 않고 null
final previousRunCrashProvider = FutureProvider<PreviousRunCrash?>((
  Ref ref,
) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  final PreviousRunLogStore logStore = ref.read(previousRunLogStoreProvider);
  final PreviousRunLogPersister logPersister = PreviousRunLogPersister(
    logStore,
  );
  final PreviousRunCrashDetector detector = PreviousRunCrashDetector(
    readPreviousExit: () => ref.read(previousProcessExitProvider.future),
    logStore: logStore,
    iosDiagnosticsReader: Platform.isIOS
        ? const PlatformIosExitDiagnosticsReader()
        : null,
    onPreviousLogRotated: logPersister.start,
  );
  try {
    return await detector.detect();
  } catch (error) {
    AppLogger.warning(
      _logTag,
      'detect failed : reason=${FailureReasonClassifier.classify(error).name}',
      error: error,
    );
    return null;
  } finally {
    // 넘겨받기 전에 실패해도 지금 로그 저장은 시작
    logPersister.start();
  }
});

/// 사용자가 "보고서 보내기"를 고른 직전 크래시: 의견 보내기 진단 정보에 붙임 (고르지 않으면 null, 기기 밖으로 나가지 않음)
final previousRunCrashForReportProvider =
    NotifierProvider<PreviousRunCrashForReportNotifier, PreviousRunCrash?>(
      PreviousRunCrashForReportNotifier.new,
    );

class PreviousRunCrashForReportNotifier extends Notifier<PreviousRunCrash?> {
  @override
  PreviousRunCrash? build() => null;

  void attach(PreviousRunCrash crash) => state = crash;
}
