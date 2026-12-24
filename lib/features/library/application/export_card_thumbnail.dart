import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/native_shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';

/// 저장 완료 카드의 영상 장면: 저장한 영상 옆에 임시 그림 추출, 시트가 닫히면 삭제
class ExportCardThumbnail {
  const ExportCardThumbnail({
    this.extractor = const NativeShotThumbnailExtractor(),
  });

  static const String _fileSuffix = '.card.jpg';

  final ShotThumbnailExtractor extractor;

  /// 추출한 그림 경로 (만들 수 없으면 null)
  Future<String?> extract(String videoPath, Duration frameTime) async {
    final String thumbnailPath = '$videoPath$_fileSuffix';
    try {
      final bool isExtracted = await extractor.extractThumbnail(
        videoPath: videoPath,
        thumbnailPath: thumbnailPath,
        frameTime: frameTime,
      );
      return isExtracted ? thumbnailPath : null;
    } catch (error) {
      AppLogger.error('export scene', 'thumbnail failed', error: error);
      return null;
    }
  }

  Future<void> delete(String thumbnailPath) async {
    try {
      await File(thumbnailPath).delete();
    } on FileSystemException {
      // 이미 지워진 임시 파일
    }
  }
}
