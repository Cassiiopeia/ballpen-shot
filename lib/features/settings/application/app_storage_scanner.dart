import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 앱이 쓰는 저장 공간: 파일 크기 합산, 임시 파일 지우기
abstract interface class AppStorageScanner {
  /// 주어진 파일들의 크기 합 (없는 파일은 0)
  Future<int> measureFiles(Iterable<String> filePaths);

  Future<int> measureTemporaryFiles();

  /// 임시 폴더 안의 것만 지움 (보관함·설정·사진첩은 대상 아님)
  Future<void> clearTemporaryFiles();
}

/// 파일 시스템 구현: 캐시 폴더, iOS 는 tmp 폴더까지
class FileAppStorageScanner implements AppStorageScanner {
  FileAppStorageScanner({
    Future<List<Directory>> Function()? resolveDirectories,
  }) : _resolveDirectories = resolveDirectories ?? _resolveDefaultDirectories;

  static const String _logTag = 'app storage';

  final Future<List<Directory>> Function() _resolveDirectories;

  /// iOS 는 영상 고르기 사본이 tmp 에 남음. Android 의 systemTemp(code_cache)는 엔진 몫이라 제외
  static Future<List<Directory>> _resolveDefaultDirectories() async =>
      <Directory>[
        await getTemporaryDirectory(),
        if (Platform.isIOS) Directory.systemTemp,
      ];

  @override
  Future<int> measureFiles(Iterable<String> filePaths) async {
    int totalBytes = 0;
    for (final String filePath in filePaths) {
      totalBytes += await _readLength(File(filePath));
    }
    return totalBytes;
  }

  @override
  Future<int> measureTemporaryFiles() async {
    int totalBytes = 0;
    for (final Directory directory in await _resolveDirectories()) {
      await for (final FileSystemEntity entry in _list(directory, true)) {
        if (entry is File) totalBytes += await _readLength(entry);
      }
    }
    return totalBytes;
  }

  @override
  Future<void> clearTemporaryFiles() async {
    for (final Directory directory in await _resolveDirectories()) {
      // 폴더 자체는 두고 바로 아래 항목만 (지울 수 없는 시스템 항목은 건너뜀)
      for (final FileSystemEntity entry in await _list(
        directory,
        false,
      ).toList()) {
        try {
          await entry.delete(recursive: true);
        } on FileSystemException catch (error) {
          AppLogger.warning(_logTag, 'delete skipped', error: error.message);
        }
      }
    }
  }

  /// 폴더 목록 (링크는 따라가지 않음, 읽지 못하면 거기서 끝)
  Stream<FileSystemEntity> _list(Directory directory, bool isRecursive) =>
      directory
          .list(recursive: isRecursive, followLinks: false)
          .handleError(
            (Object error) =>
                AppLogger.warning(_logTag, 'list skipped', error: error),
            test: (dynamic error) => error is FileSystemException,
          );

  Future<int> _readLength(File file) async {
    try {
      return await file.length();
    } on FileSystemException {
      return 0;
    }
  }
}
