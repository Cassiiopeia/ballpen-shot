import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/core/storage/utf8_file_reader.dart';
import 'package:ballpen_shot/features/library/application/shot_index_recovery.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';

/// 색인 파일 입출력: 읽기(깨지면 다시 만들기), 임시 파일 > 확인 > 직전 정상본 남기기 > rename 교체
class ShotIndexFile {
  ShotIndexFile(
    String indexFilePath, {
    DateTime Function() readNow = DateTime.now,
  }) : _readNow = readNow,
       _indexFile = File(indexFilePath),
       _backupFile = File('$indexFilePath$backupFileSuffix'),
       _corruptFile = File('$indexFilePath$corruptFileSuffix');

  // 직전 정상본: index.json.bak
  static const String backupFileSuffix = '.bak';
  // 읽지 못한 색인 보관: index.json.corrupt (두 번째부터 뒤에 시각)
  static const String corruptFileSuffix = '.corrupt';

  final File _indexFile;
  final File _backupFile;
  final File _corruptFile;
  // 복구한 최근 삭제의 지운 시각
  final DateTime Function() _readNow;
  // 지금 색인을 이번 실행에 정상으로 읽었거나 직접 씀 (정상본으로 남길 때 다시 풀지 않음)
  bool _isIndexVerified = false;

  /// 색인 읽기: 처음 쓰는 폴더면 빈 색인, 깨졌거나 사라졌으면 보관 후 다시 만든 색인
  /// 파일을 못 여는 오류(FileSystemException)는 그대로 던짐: 빈 목록으로 덮어쓰지 않게
  Future<ShotLibraryIndex> read() async {
    // 쓰다 만 임시 파일 정리 (교체 전 중단된 흔적)
    final File temporaryFile = AtomicFileWriter.temporaryFileFor(_indexFile);
    if (await temporaryFile.exists()) await temporaryFile.delete();
    final bool hasIndexFile = await _indexFile.exists();
    if (hasIndexFile) {
      try {
        final ShotLibraryIndex index = _parse(await readUtf8Text(_indexFile));
        _isIndexVerified = true;
        return index;
      } on FormatException catch (error) {
        AppLogger.error('shot library index', 'unreadable', error: error);
        await _keepCorruptCopy();
      }
    }
    final ShotLibraryIndex recovered = await ShotIndexRecovery.recover(
      damagedFile: hasIndexFile ? _indexFile : _corruptFile,
      backupFile: _backupFile,
      shotsDirectory: _indexFile.parent,
      now: _readNow(),
    );
    // 살린 것이 있을 때만 씀 (빈 목록을 깨진 색인 위에 저장하지 않음)
    if (recovered.shots.isNotEmpty || recovered.trashedShots.isNotEmpty) {
      try {
        await write(recovered);
      } on FileSystemException catch (error) {
        AppLogger.warning(
          'shot library index',
          'recovered index write failed',
          error: error.message,
        );
      }
    }
    return recovered;
  }

  /// 글 > 색인 (shots 목록이 없는 객체도 깨진 것: 앱은 늘 shots 를 씀)
  static ShotLibraryIndex _parse(String text) {
    final Object? json = jsonDecode(text);
    if (json is! Map || json['shots'] is! List) {
      throw const FormatException('shot index has no shot list');
    }
    return ShotLibraryIndex.fromJson(json);
  }

  /// 깨진 색인을 옆에 복사 (원래 자리는 새 색인을 쓸 때까지 그대로: 중간에 꺼지면 다시 시도)
  Future<void> _keepCorruptCopy() async {
    File destination = _corruptFile;
    if (await destination.exists()) {
      if (listEquals(
        await destination.readAsBytes(),
        await _indexFile.readAsBytes(),
      )) {
        return;
      }
      destination = File(
        '${_corruptFile.path}.${DateTime.now().millisecondsSinceEpoch}',
      );
    }
    await _indexFile.copy(destination.path);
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

  /// 지우는 색인 교체: 공간 부족이면 직전 정상본과 [freeMore] 를 비우고 한 번 더 (지금 색인은 rename 전까지 그대로)
  /// 지금 색인을 정상으로 읽지 못한 실행: 직전 정상본이 복구 원본이라 남김
  Future<void> writeFreeingSpace(
    ShotLibraryIndex index, {
    required Future<void> Function() freeMore,
  }) async {
    try {
      await write(index);
    } on FileSystemException catch (error) {
      if (!FailureReasonClassifier.isStorageFull(error)) rethrow;
      AppLogger.warning('shot library index', 'storage full : free and retry');
      if (_isIndexVerified) await _deleteIfPresent(_backupFile);
      await freeMore();
      await write(index);
    }
  }

  /// 색인 교체: 임시 파일에 쓰기 > 다시 읽어 확인 > 지금 색인을 직전 정상본으로 > rename (중간 실패 시 기존 색인 유지)
  Future<void> write(ShotLibraryIndex index) async {
    final String contents = jsonEncode(index.toJson());
    try {
      await AtomicFileWriter.replaceString(
        _indexFile,
        contents,
        beforeReplace: (File temporaryFile) async {
          if (await temporaryFile.readAsString() != contents) {
            throw FileSystemException('written index differs', _indexFile.path);
          }
          await _keepBackup();
        },
      );
    } on FileSystemException {
      // 쓰다 만 임시 파일이 남은 공간을 차지하지 않게
      await _deleteIfPresent(AtomicFileWriter.temporaryFileFor(_indexFile));
      rethrow;
    }
    _isIndexVerified = true;
  }

  Future<void> _deleteIfPresent(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library index',
        'delete failed',
        error: error.message,
      );
    }
  }

  /// 지금 색인이 정상이면 직전 정상본으로 복사 (실패해도 저장은 계속, 깨진 색인은 복사하지 않음)
  Future<void> _keepBackup() async {
    if (!await _indexFile.exists()) return;
    try {
      if (!_isIndexVerified) _parse(await readUtf8Text(_indexFile));
      final File temporaryFile = AtomicFileWriter.temporaryFileFor(_backupFile);
      await _indexFile.copy(temporaryFile.path);
      await temporaryFile.rename(_backupFile.path);
    } on FormatException {
      return;
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library index',
        'backup failed',
        error: error.message,
      );
      await _deleteIfPresent(AtomicFileWriter.temporaryFileFor(_backupFile));
    }
  }
}
