import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// 검은 미리보기 판정: 없거나 빈 파일, 또는 화면 전체가 거의 검정
class ShotThumbnailBlankChecker {
  const ShotThumbnailBlankChecker._();

  // 검은 JPEG 은 작게 압축됨 (270x480 약 4KB, 일반 사진 약 35KB): 이 크기 이상은 열지 않음
  static const int maximumBlankFileBytes = 8 * 1024;
  // 거의 검정으로 보는 채널 최댓값 (0..255)
  static const int maximumBlankChannelValue = 16;
  static const int _bytesPerPixel = 4;

  static Future<bool> isBlank(String thumbnailPath) async {
    try {
      final File file = File(thumbnailPath);
      if (!await file.exists()) return true;
      final int fileBytes = await file.length();
      if (fileBytes == 0) return true;
      if (fileBytes >= maximumBlankFileBytes) return false;
      return await _isAllDark(await file.readAsBytes());
    } catch (_) {
      // 읽거나 풀 수 없으면 판정하지 않음
      return false;
    }
  }

  static Future<bool> _isAllDark(Uint8List encodedBytes) async {
    final ui.Codec codec = await ui.instantiateImageCodec(encodedBytes);
    final ui.Image image = (await codec.getNextFrame()).image;
    codec.dispose();
    final ByteData? pixels = await image.toByteData();
    image.dispose();
    if (pixels == null) return false;
    for (int offset = 0; offset < pixels.lengthInBytes; offset++) {
      // 알파 채널 제외
      if (offset % _bytesPerPixel == _bytesPerPixel - 1) continue;
      if (pixels.getUint8(offset) > maximumBlankChannelValue) return false;
    }
    return true;
  }
}
