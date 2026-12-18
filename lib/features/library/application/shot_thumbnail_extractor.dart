/// 미리보기 추출 계약: 영상의 지정 시각 장면 > JPEG 파일
abstract class ShotThumbnailExtractor {
  /// 만들었으면 true (만들 수 없는 영상은 false 또는 예외)
  Future<bool> extractThumbnail({
    required String videoPath,
    required String thumbnailPath,
    required Duration frameTime,
  });
}
