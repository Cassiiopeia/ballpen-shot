import 'dart:io';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';

/// 미리보기 쓰기: 추출 > 파일 확인, 실패 허용
class ShotThumbnailWriter {
  const ShotThumbnailWriter(this._extractor);

  final ShotThumbnailExtractor _extractor;

  /// 미리보기 없이 저장된 샷 보충 (채운 것이 없으면 받은 색인 그대로)
  Future<ShotLibraryIndex> fillMissing(
    ShotLibraryIndex index, {
    required String Function(String shotId) toThumbnailRelativePath,
    required String Function(String relativePath) toAbsolutePath,
  }) async {
    ShotLibraryIndex filledIndex = index;
    for (final Shot shot in index.shots) {
      if (shot.thumbnailRelativePath != null) continue;
      final String thumbnailRelativePath = toThumbnailRelativePath(shot.id);
      final bool hasThumbnail = await write(
        videoPath: toAbsolutePath(shot.videoRelativePath),
        thumbnailPath: toAbsolutePath(thumbnailRelativePath),
      );
      if (!hasThumbnail) continue;
      filledIndex = filledIndex.withShotReplaced(
        shot.copyWith(thumbnailRelativePath: thumbnailRelativePath),
      );
    }
    return filledIndex;
  }

  Future<bool> write({
    required String videoPath,
    required String thumbnailPath,
  }) async {
    try {
      final bool isExtracted = await _extractor.extractThumbnail(
        videoPath: videoPath,
        thumbnailPath: thumbnailPath,
      );
      return isExtracted && await File(thumbnailPath).exists();
    } catch (error) {
      AppLogger.warning(
        'shot library thumbnail',
        'extract failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return false;
    }
  }
}
