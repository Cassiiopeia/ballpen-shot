import 'dart:typed_data';

import '../domain/gray_frame.dart';
import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';

/// 원본 화면 화소(RGB 순서) > 영역만 자른 밝기(RGB 최댓값)·파랑 평면, 또는 영역 RGB
abstract final class RegionPlaneConverter {
  static RegionFrame cut({
    required Uint8List pixels,
    required int imageWidth,
    required int bytesPerPixel,
    required PixelRegion region,
    required double timeSeconds,
  }) {
    final Uint8List brightness = Uint8List(region.width * region.height);
    final Uint8List blue = Uint8List(region.width * region.height);
    int output = 0;
    for (int row = region.top; row < region.top + region.height; row++) {
      int index = (row * imageWidth + region.left) * bytesPerPixel;
      for (
        int column = 0;
        column < region.width;
        column++, output++, index += bytesPerPixel
      ) {
        final int red = pixels[index], green = pixels[index + 1];
        final int blueLevel = pixels[index + 2];
        final int warmer = red > green ? red : green;
        brightness[output] = warmer > blueLevel ? warmer : blueLevel;
        blue[output] = blueLevel;
      }
    }
    GrayFrame toPlane(Uint8List plane) => GrayFrame(
      width: region.width,
      height: region.height,
      pixels: plane,
      timeSeconds: timeSeconds,
    );
    return RegionFrame(brightness: toPlane(brightness), blue: toPlane(blue));
  }

  /// 영역만 자른 RGB (모델 입력용, 왼쪽 위 = 영역 위치)
  static RgbPlane cutColor({
    required Uint8List pixels,
    required int imageWidth,
    required int bytesPerPixel,
    required PixelRegion region,
  }) {
    final Uint8List rgb = Uint8List(region.width * region.height * 3);
    int output = 0;
    for (int row = region.top; row < region.top + region.height; row++) {
      int index = (row * imageWidth + region.left) * bytesPerPixel;
      for (int column = 0; column < region.width; column++) {
        rgb[output++] = pixels[index];
        rgb[output++] = pixels[index + 1];
        rgb[output++] = pixels[index + 2];
        index += bytesPerPixel;
      }
    }
    return RgbPlane(
      width: region.width,
      height: region.height,
      rgb: rgb,
      left: region.left,
      top: region.top,
    );
  }
}
