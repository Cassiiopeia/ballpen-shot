import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/field_feedback/data/process_scoped_file_store.dart';

/// 최근 분석 요약 파일 보관 (앱 안 지원 폴더): 지금 프로세스의 최근 분석 요약을 덮어쓰고, 시작할 때 직전 프로세스 요약으로 넘김
/// 파일: {지원 폴더}/field_feedback/last_analysis_current.json > 다음 실행에서 last_analysis_previous.json
class LastAnalysisFileStore {
  LastAnalysisFileStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _fileStore = ProcessScopedFileStore(
         resolveSupportDirectory: resolveSupportDirectory,
         currentFileName: 'last_analysis_current.json',
         previousFileName: 'last_analysis_previous.json',
       );

  final ProcessScopedFileStore _fileStore;

  /// 직전 프로세스 요약으로 넘기고 그 요약을 돌려줌 (없거나 모양이 다르면 null)
  Future<Map<String, Object?>?> rotateAndReadPrevious() async {
    final String? previousContents = await _fileStore.rotateAndReadPrevious();
    if (previousContents == null) return null;
    try {
      final Object? decoded = jsonDecode(previousContents);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> writeCurrent(Map<String, Object?> summary) =>
      _fileStore.writeCurrent(jsonEncode(summary));
}
