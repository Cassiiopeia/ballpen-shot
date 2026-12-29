import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// HDR > SDR 교체와 복구: 영상 자리가 비고 .hdr_original 만 남으면 원본 이름 되돌림
abstract final class ShotHdrSwapRecovery {
  /// 원본 보존 이름으로 옮기고 SDR 사본을 영상 자리에 (실패하면 원본을 바로 되돌리고 false)
  static Future<bool> swap(String videoPath, String convertedPath) async {
    try {
      await File(videoPath).rename('$videoPath${Shot.hdrOriginalSuffix}');
      await File(convertedPath).rename(videoPath);
      return true;
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library video color',
        'swap failed : keep original',
        error: error.message,
      );
      await restore(<String>[videoPath]);
      return false;
    }
  }

  static Future<void> restore(Iterable<String> videoPaths) async {
    for (final String videoPath in videoPaths) {
      final File original = File('$videoPath${Shot.hdrOriginalSuffix}');
      try {
        if (await File(videoPath).exists() || !await original.exists()) {
          continue;
        }
        await original.rename(videoPath);
        AppLogger.info('shot library video color', 'original restored');
      } on FileSystemException catch (error) {
        AppLogger.warning(
          'shot library video color',
          'restore failed',
          error: error.message,
        );
      }
    }
  }
}
