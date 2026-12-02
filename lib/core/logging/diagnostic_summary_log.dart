import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

/// 최근 분석 요약 보관: 영상 한 건의 내부 판단값을 여러 줄 묶음으로 최근 N건만 유지
/// 사용자가 직접 보내는 용도라 영상 파일 이름(한글 포함)은 유지, 폴더 경로·이메일·제어문자는 제거
abstract final class DiagnosticSummaryLog {
  // 보관하는 최근 분석 수
  static const int capacity = 10;

  static final Queue<String> _summaries = Queue<String>();

  /// 요약 한 건 추가 (가득 차면 가장 오래된 것 제거)
  static void record(List<String> summaryLines) {
    _summaries.addLast(
      summaryLines.map(LogValueSanitizer.sanitizeKeepingUnicode).join('\n'),
    );
    while (_summaries.length > capacity) {
      _summaries.removeFirst();
    }
  }

  /// 최근 요약 (오래된 순, 최대 maximumCount건)
  static List<String> recentSummaries({int? maximumCount}) {
    final List<String> summaries = _summaries.toList();
    if (maximumCount == null || summaries.length <= maximumCount) {
      return summaries;
    }
    return summaries.sublist(summaries.length - maximumCount);
  }

  @visibleForTesting
  static void clearForTest() => _summaries.clear();
}
