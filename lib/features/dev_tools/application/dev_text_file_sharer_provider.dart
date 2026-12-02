import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/dev_tools/data/dev_text_file_sharer.dart';

/// 글 파일 공유 (시험에서는 가짜로 교체)
final devTextFileSharerProvider = Provider<DevTextFileSharer>(
  (Ref ref) => const DevTextFileSharer(),
);

/// 로그 파일 내용: 최근 분석 요약 > 최근 로그 (오래된 순)
String buildDevLogFileText() {
  final StringBuffer text = StringBuffer()
    ..writeln('[recent analyses]')
    ..writeln(DiagnosticSummaryLog.recentSummaries().join('\n\n'))
    ..writeln()
    ..writeln('[recent logs]')
    ..writeln(AppLogger.recentLines().join('\n'));
  return text.toString();
}
