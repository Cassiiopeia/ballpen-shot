import 'dart:typed_data';

import '../domain/gray_frame.dart';
import '../domain/region_frame.dart';

/// 원본 화면 화소(RGB 순서) > 영역만 자른 밝기(RGB 최댓값)·파랑 평면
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
}
