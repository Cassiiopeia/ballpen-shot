import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/video/export_directory_name.dart';

/// 앱이 임시 폴더에 만드는 영상: 들여온 사본 삭제, 지난 실행이 남긴 사본·저장용 폴더 정리
/// 임시 폴더 밖(갤러리 원본, 보관함)은 대상 아님
class TemporaryVideoCopies {
  const TemporaryVideoCopies({
    Future<List<Directory>> Function()? resolveDirectories,
  }) : _resolveDirectories = resolveDirectories;

  // 앱이 만든 SDR 사본 이름: sdr_import_{마이크로초}.mp4
  static const String sdrCopyNamePrefix = 'sdr_import_';
  // 정리 대상이 되는 나이: 이번에 고른 영상·공유받은 영상과 겹치지 않는 값
  static const Duration leftoverMinimumAge = Duration(days: 1);
  static const String _logTag = 'temporary video';

  static final RegExp _sdrCopyName = RegExp('^$sdrCopyNamePrefix\\d+\\.mp4\$');
  static final RegExp _exportDirectoryName = RegExp(
    '^$exportDirectoryNamePrefix(\\d+)\$',
  );
  // 영상 선택기가 사본마다 만드는 폴더 이름 (UUID)
  static final RegExp _pickerDirectoryName = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _videoName = RegExp(
    r'\.(mp4|mov|m4v|3gp|webm|mkv|avi)$',
    caseSensitive: false,
  );

  final Future<List<Directory>> Function()? _resolveDirectories;

  /// 임시 폴더 2곳: 캐시 폴더(Android 선택기 사본), 시스템 임시 폴더(iOS 선택기 사본)
  Future<List<Directory>> _directories() async {
    final Future<List<Directory>> Function()? resolve = _resolveDirectories;
    if (resolve != null) return resolve();
    Directory? cacheDirectory;
    try {
      cacheDirectory = await getTemporaryDirectory();
    } catch (error) {
      AppLogger.warning(_logTag, 'cache directory unknown', error: error);
    }
    return <Directory>[?cacheDirectory, Directory.systemTemp];
  }

  /// 사용 끝난 사본 삭제 (임시 폴더 안 파일만, 빈 하위 폴더도, 실패는 무시)
  Future<void> delete(String path) async {
    try {
      final File file = File(path);
      final String realPath = await file.resolveSymbolicLinks();
      for (final Directory directory in await _directories()) {
        if (!await directory.exists()) continue;
        final String root = await directory.resolveSymbolicLinks();
        if (!realPath.startsWith('$root/')) continue;
        final Directory parent = File(realPath).parent;
        await File(realPath).delete();
        if (parent.path != root && await parent.list().isEmpty) {
          await parent.delete();
        }
        return;
      }
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'temporary video copies',
        'delete failed',
        error: error,
      );
    }
  }

  /// 오래된 SDR 사본, 영상만 남은 선택기 폴더, now 전에 만든 저장용 폴더 삭제
  /// now 는 앱을 켠 때: 그 뒤에 만든 저장용 폴더(지금 저장 중)는 건드리지 않음
  Future<void> deleteLeftovers({required DateTime now}) async {
    if (kIsWeb) return;
    int deletedCount = 0;
    for (final Directory directory in await _directories()) {
      try {
        if (!await directory.exists()) continue;
        await for (final FileSystemEntity entry in directory.list(
          followLinks: false,
        )) {
          if (await _deleteIfLeftover(entry, now)) deletedCount++;
        }
      } on FileSystemException catch (error) {
        AppLogger.warning(_logTag, 'sweep skipped', error: error.message);
      }
    }
    if (deletedCount > 0) {
      AppLogger.info(_logTag, 'leftovers deleted : count=$deletedCount');
    }
  }

  /// 항목 하나: 이름 확인 > 저장용 폴더는 만든 때, 그 밖은 나이 확인 > 삭제
  Future<bool> _deleteIfLeftover(FileSystemEntity entry, DateTime now) async {
    final String name = entry.uri.pathSegments.lastWhere(
      (String segment) => segment.isNotEmpty,
    );
    final RegExpMatch? export = entry is Directory
        ? _exportDirectoryName.firstMatch(name)
        : null;
    if (export != null) {
      final int? createdAt = int.tryParse(export.group(1)!);
      if (createdAt == null || createdAt >= now.microsecondsSinceEpoch) {
        return false;
      }
      return _delete(entry);
    }
    final bool isSdrCopy = entry is File && _sdrCopyName.hasMatch(name);
    final bool isPickerDirectory =
        entry is Directory && _pickerDirectoryName.hasMatch(name);
    if (!isSdrCopy && !isPickerDirectory) return false;
    try {
      // 수정 시각은 iOS 사본이 원본 값을 물려받아, 사본이 생긴 때는 변경 시각(changed)으로 봄
      final FileStat stat = await entry.stat();
      if (now.difference(stat.changed) < leftoverMinimumAge) return false;
      if (entry is Directory && !await _hasOnlyVideos(entry)) return false;
    } on FileSystemException catch (error) {
      AppLogger.warning(_logTag, 'delete skipped', error: error.message);
      return false;
    }
    return _delete(entry);
  }

  Future<bool> _delete(FileSystemEntity entry) async {
    try {
      await entry.delete(recursive: true);
      return true;
    } on FileSystemException catch (error) {
      AppLogger.warning(_logTag, 'delete skipped', error: error.message);
      return false;
    }
  }

  Future<bool> _hasOnlyVideos(Directory directory) => directory
      .list(followLinks: false)
      .every(
        (FileSystemEntity child) =>
            child is File && _videoName.hasMatch(child.path),
      );
}
