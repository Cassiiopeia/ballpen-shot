import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

// 오류 로그에 붙이는 스택 위쪽 프레임 수 (#281, 직전 프로세스 앱 로그로 자동 보고에 포함)
const int _stackTopFrameCount = 4;

/// 잡히지 않은 오류 경계: 프레임워크 오류, 비동기 오류 > 로그 기록 + 스택 위쪽 한 줄 (기존 오류 표시는 유지)
void installAppErrorBoundary() {
  final FlutterExceptionHandler? previousHandler = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error(
      'app framework error',
      details.library ?? 'flutter',
      error: details.exception,
    );
    _logStackTop('app framework error', details.stack);
    previousHandler?.call(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
    AppLogger.error(
      'app uncaught error',
      'unhandled async error',
      error: error,
    );
    _logStackTop('app uncaught error', stackTrace);
    // false: 기본 처리(콘솔 출력) 유지
    return false;
  };
}

/// 스택 > 위쪽 프레임 몇 개를 " | " 로 이은 한 줄 (스택 없으면 기록 안 함)
void _logStackTop(String tag, StackTrace? stackTrace) {
  if (stackTrace == null) return;
  final String stackTop = stackTrace
      .toString()
      .split('\n')
      .map((String frame) => frame.trim())
      .where((String frame) => frame.isNotEmpty)
      .take(_stackTopFrameCount)
      .join(' | ');
  if (stackTop.isEmpty) return;
  AppLogger.error(tag, 'stack top : $stackTop');
}
