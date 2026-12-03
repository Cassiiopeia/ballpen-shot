import 'dart:typed_data';

import 'gray_frame.dart';
import 'plane_transform.dart';

/// 다시 그린 조각, 화면 밖 화소 표시(1: 밖)와 그 비율
typedef WarpedFrame = ({
  GrayFrame frame,
  Uint8List outside,
  double outsideRatio,
});

/// 대상 프레임에서 기준 좌표의 직사각형을 다시 그림 (쌍선형, 화면 밖은 0)
abstract final class FrameWarper {
  static WarpedFrame warp(
    GrayFrame source,
    PlaneTransform transform, {
    required int left,
    required int top,
    required int width,
    required int height,
  }) {
    final Uint8List pixels = Uint8List(width * height);
    final Uint8List from = source.pixels;
    final List<double> m = transform.matrix;
    final Uint8List outside = Uint8List(width * height);
    int outsideCount = 0;
    for (int row = 0; row < height; row++) {
      final double y = (top + row).toDouble();
      for (int column = 0; column < width; column++) {
        final double x = (left + column).toDouble();
        final double w = m[6] * x + m[7] * y + m[8];
        final double u = (m[0] * x + m[1] * y + m[2]) / w;
        final double v = (m[3] * x + m[4] * y + m[5]) / w;
        if (u < 0 || v < 0 || u >= source.width - 1 || v >= source.height - 1) {
          outside[row * width + column] = 1;
          outsideCount++;
          continue;
        }
        final int wholeU = u.floor(), wholeV = v.floor();
        final double partU = u - wholeU, partV = v - wholeV;
        final int index = wholeV * source.width + wholeU;
        pixels[row * width + column] =
            (from[index] * (1 - partU) * (1 - partV) +
                    from[index + 1] * partU * (1 - partV) +
                    from[index + source.width] * (1 - partU) * partV +
                    from[index + source.width + 1] * partU * partV)
                .round();
      }
    }
    return (
      frame: GrayFrame(
        width: width,
        height: height,
        pixels: pixels,
        timeSeconds: source.timeSeconds,
      ),
      outside: outside,
      outsideRatio: outsideCount / pixels.length,
    );
  }

  /// 정사각 평균 축소
  static GrayFrame shrink(GrayFrame source, int factor) {
    final int width = source.width ~/ factor, height = source.height ~/ factor;
    final Uint8List pixels = Uint8List(width * height);
    final int area = factor * factor;
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        int sum = 0;
        for (int dy = 0; dy < factor; dy++) {
          final int start = (row * factor + dy) * source.width;
          for (int dx = 0; dx < factor; dx++) {
            sum += source.pixels[start + column * factor + dx];
          }
        }
        pixels[row * width + column] = (sum + area ~/ 2) ~/ area;
      }
    }
    return GrayFrame(
      width: width,
      height: height,
      pixels: pixels,
      timeSeconds: source.timeSeconds,
    );
  }
}
