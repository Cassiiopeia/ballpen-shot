import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';

import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';

/// 기기 기본 기능으로 미리보기 추출 (iOS·Android)
class NativeShotThumbnailExtractor implements ShotThumbnailExtractor {
  const NativeShotThumbnailExtractor();

  // 미리보기 최대 한 변 (픽셀): 3열 격자 칸 3배 밀도까지
  static const int maximumThumbnailPixels = 480;
  // JPEG 품질 (0..100)
  static const int thumbnailQuality = 80;
  static const String _thumbnailFormat = 'jpeg';
  // 추출 시각 (밀리초): 아이폰 영상은 첫 프레임이 0초보다 늦어 0초 추출 실패
  static const int thumbnailTimeMilliseconds = 100;

  @override
  Future<bool> extractThumbnail({
    required String videoPath,
    required String thumbnailPath,
  }) {
    return FcNativeVideoThumbnail().saveThumbnailToFile(
      srcFile: videoPath,
      destFile: thumbnailPath,
      width: maximumThumbnailPixels,
      height: maximumThumbnailPixels,
      format: _thumbnailFormat,
      quality: thumbnailQuality,
      at: FcVideoThumbnailTime(
        thumbnailTimeMilliseconds,
        FcVideoThumbnailTimeUnit.milliseconds,
      ),
    );
  }
}
