import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_log_entry.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

/// 앱 전체 단일 로거: 최근 로그 링 버퍼 보관, 값 정리, 디버그 빌드에서만 콘솔 출력
/// 로그 문구는 영어, 형식 "[기능 동작] 내용" (예: [auto track failed] timed out after 30s)
abstract final class AppLogger {
  // 링 버퍼에 남기는 최근 로그 수
  static const int bufferCapacity = 300;

  static final Queue<AppLogEntry> _entries = Queue<AppLogEntry>();
  static int _recordedCount = 0;

  // 시험에서 시각을 고정하기 위한 주입 지점
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static void info(String tag, String message) =>
      _record(AppLogLevel.info, tag, message);

  static void warning(String tag, String message, {Object? error}) =>
      _record(AppLogLevel.warning, tag, message, error: error);

  static void error(String tag, String message, {Object? error}) =>
      _record(AppLogLevel.error, tag, message, error: error);

  /// 지금까지 기록한 줄 수 (파일 저장이 바뀐 때만 쓰게 하는 변경 표시)
  static int get recordedCount => _recordedCount;

  /// 최근 로그 줄 (오래된 순)
  static List<String> recentLines({int? maximumCount}) {
    final List<String> lines = <String>[
      for (final AppLogEntry entry in _entries) entry.toLine(),
    ];
    if (maximumCount == null || lines.length <= maximumCount) return lines;
    return lines.sublist(lines.length - maximumCount);
  }

  @visibleForTesting
  static void clearForTest() => _entries.clear();

  /// 정리 > 버퍼 추가(가득 차면 가장 오래된 것 제거) > 디버그 콘솔 출력
  static void _record(
    AppLogLevel level,
    String tag,
    String message, {
    Object? error,
  }) {
    final String detail = error == null ? message : '$message : $error';
    final AppLogEntry entry = AppLogEntry(
      time: clock(),
      level: level,
      message:
          '[${LogValueSanitizer.sanitize(tag)}] '
          '${LogValueSanitizer.sanitize(detail)}',
    );
    _entries.addLast(entry);
    _recordedCount++;
    while (_entries.length > bufferCapacity) {
      _entries.removeFirst();
    }
    if (kDebugMode) debugPrint(entry.toLine());
  }
}
