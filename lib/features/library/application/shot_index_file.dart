import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/core/storage/utf8_file_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';

/// 색인 파일 입출력: 읽기(깨진 파일 격리), 임시 파일 > rename 교체 쓰기
class ShotIndexFile {
  ShotIndexFile(String indexFilePath)
    : _indexFile = File(indexFilePath),
      _corruptFile = File('$indexFilePath$corruptFileSuffix');

  // 읽지 못한 색인 보관: index.json.corrupt
  static const String corruptFileSuffix = '.corrupt';

  final File _indexFile;
  final File _corruptFile;

  /// 색인 읽기: 파일 없음 > 빈 색인, 깨진 파일 > 격리 후 빈 색인
  Future<ShotLibraryIndex> read() async {
    // 쓰다 만 임시 파일 정리 (교체 전 중단된 흔적)
    final File temporaryFile = AtomicFileWriter.temporaryFileFor(_indexFile);
    if (await temporaryFile.exists()) await temporaryFile.delete();
    if (!await _indexFile.exists()) return ShotLibraryIndex.empty;
    try {
      return ShotLibraryIndex.fromJson(
        jsonDecode(await readUtf8Text(_indexFile)),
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

  /// 색인 파일이 아직 없을 때만 쓰기
  Future<void> writeIfMissing(ShotLibraryIndex index) async {
    if (!await _indexFile.exists()) await write(index);
  }

  /// 샷 파일을 지워도 되는지 판단할 색인 원문 (색인이 없거나 깨졌거나 격리한 색인이 있으면 null)
  Future<String?> readTrustedText() async {
    if (await _corruptFile.exists() || !await _indexFile.exists()) return null;
    try {
      return await readUtf8Text(_indexFile);
    } on FormatException {
      return null;
    }
  }

  /// 색인 교체: 임시 파일에 전부 쓴 뒤 rename (중간 실패 시 기존 색인 유지)
  Future<void> write(ShotLibraryIndex index) async {
    await AtomicFileWriter.replaceString(
      _indexFile,
      jsonEncode(index.toJson()),
    );
  }
}
