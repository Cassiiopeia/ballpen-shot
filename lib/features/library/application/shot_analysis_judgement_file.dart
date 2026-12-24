import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/core/storage/utf8_file_reader.dart';

/// 샷 분석 판단값 파일 입출력: shots/<샷id>.analysis.json (내용 형식은 auto_track AnalysisJudgement 가 정함)
/// 읽기: 파일 없음·깨진 파일 > null (색인과 달리 격리하지 않고 다음 분석이 덮어씀)
abstract final class ShotAnalysisJudgementFile {
  // 파일 이름 끝: {샷id}.analysis.json
  static const String fileNameSuffix = '.analysis.json';
  static const String _logTag = 'shot analysis judgement';

  /// 샷 폴더 기준 파일 이름
  static String fileNameFor(String shotId) => '$shotId$fileNameSuffix';

  /// 통째 교체 쓰기 (임시 파일 > rename)
  static Future<void> write(File file, Map<String, Object?> judgementJson) =>
      AtomicFileWriter.replaceString(file, jsonEncode(judgementJson));

  static Future<Map<String, Object?>?> read(File file) async {
    if (!await file.exists()) return null;
    try {
      final Object? decoded = jsonDecode(await readUtf8Text(file));
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException catch (error) {
      AppLogger.warning(_logTag, 'unreadable, ignored', error: error.message);
      return null;
    }
  }
}
