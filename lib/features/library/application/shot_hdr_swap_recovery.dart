import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// HDR > SDR 교체 중 앱이 꺼진 샷 복구: 영상 자리가 비고 .hdr_original 만 남으면 원본 이름 되돌림
abstract final class ShotHdrSwapRecovery {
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
