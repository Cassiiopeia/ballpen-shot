import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';

/// 색인 파일 입출력: 읽기(깨진 파일 격리), 임시 파일 > rename 교체 쓰기
class ShotIndexFile {
  ShotIndexFile(String indexFilePath)
    : _indexFile = File(indexFilePath),
      _temporaryFile = File('$indexFilePath$temporaryFileSuffix'),
      _corruptFile = File('$indexFilePath$corruptFileSuffix');

  // 쓰는 중인 임시 파일: index.json.tmp
  static const String temporaryFileSuffix = '.tmp';
  // 읽지 못한 색인 보관: index.json.corrupt
  static const String corruptFileSuffix = '.corrupt';

  final File _indexFile;
  final File _temporaryFile;
  final File _corruptFile;

  /// 색인 읽기: 파일 없음 > 빈 색인, 깨진 파일 > 격리 후 빈 색인
  Future<ShotLibraryIndex> read() async {
    // 쓰다 만 임시 파일 정리 (교체 전 중단된 흔적)
    if (await _temporaryFile.exists()) await _temporaryFile.delete();
    if (!await _indexFile.exists()) return ShotLibraryIndex.empty;
    try {
      return ShotLibraryIndex.fromJson(
        jsonDecode(await _indexFile.readAsString()),
      );
    } on FormatException catch (error) {
      AppLogger.error(
        'shot library index',
        'unreadable, quarantined',
        error: error,
      );
      await _indexFile.rename(_corruptFile.path);
      return ShotLibraryIndex.empty;
    }
  }

  /// 색인 교체: 임시 파일에 전부 쓴 뒤 rename (중간 실패 시 기존 색인 유지)
  Future<void> write(ShotLibraryIndex index) async {
    await _temporaryFile.writeAsString(jsonEncode(index.toJson()), flush: true);
    await _temporaryFile.rename(_indexFile.path);
  }
}
