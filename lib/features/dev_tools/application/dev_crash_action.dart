import 'dart:async';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_persister.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_native_abort_unsupported.dart'
    if (dart.library.ffi) 'package:ballpen_shot/features/dev_tools/application/dev_native_abort_ffi.dart';

/// 앱 비정상 종료 내기 (크래시 보고 확인용): 로그 저장 뒤 네이티브 abort 호출 > 프로세스가 크래시로 끝남 (Android crash, iOS 크래시 진단)
abstract final class DevCrashAction {
  static const String _logTag = 'dev crash';
  // 직전 로그가 파일에 저장될 시간 (저장 간격 + 1초)
  static const Duration _logSaveWait = Duration(seconds: 1);

  static Future<void> crashApp() async {
    AppLogger.warning(_logTag, 'crash requested');
    await Future<void>.delayed(
      PreviousRunLogPersister.flushInterval + _logSaveWait,
    );
    abortNativeProcess();
  }
}
