import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 잡히지 않은 오류 경계: 프레임워크 오류, 비동기 오류 > 로그 기록 (기존 오류 표시는 유지)
void installAppErrorBoundary() {
  final FlutterExceptionHandler? previousHandler = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error(
      'app framework error',
      details.library ?? 'flutter',
      error: details.exception,
    );
    previousHandler?.call(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
    AppLogger.error(
      'app uncaught error',
      'unhandled async error',
      error: error,
    );
    // false: 기본 처리(콘솔 출력) 유지
    return false;
  };
}
