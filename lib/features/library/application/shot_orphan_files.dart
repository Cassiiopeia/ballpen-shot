import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_index_file.dart';

/// 색인에 없는 샷 파일 정리: 저장·삭제 중 앱이 꺼져 남은 영상·미리보기·판단값
/// 색인 원문에 id 가 한 번이라도 나오면 남김 (읽지 못해 건너뛴 샷 보호)
abstract final class ShotOrphanFiles {
  // 샷 파일 이름 앞부분: shot_{마이크로초}_{16진수 4자리}
  static final RegExp _shotFileName = RegExp(r'^(shot_\d+_[0-9a-f]{4})[._]');

  static Future<void> delete(
    Directory shotsDirectory,
    ShotIndexFile indexFile,
  ) async {
    try {
      final String? indexText = await indexFile.readTrustedText();
      if (indexText == null) return;
      int deletedCount = 0;
      await for (final FileSystemEntity entry in shotsDirectory.list(
        followLinks: false,
      )) {
        if (entry is! File) continue;
        final String? shotId = _shotFileName
            .firstMatch(entry.uri.pathSegments.last)
            ?.group(1);
        if (shotId == null || indexText.contains(shotId)) continue;
        await entry.delete();
        deletedCount++;
      }
      if (deletedCount > 0) {
        AppLogger.info(
          'shot library orphan',
          'files deleted : count=$deletedCount',
        );
      }
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library orphan',
        'sweep skipped',
        error: error.message,
      );
    }
  }
}
