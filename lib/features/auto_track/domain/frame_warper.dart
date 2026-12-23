import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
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
    final Uint8List outside = Uint8List(width * height);
    final List<double> m = transform.matrix;
    // 출력 버퍼는 위에서 같은 크기로 만듦: 원본 크기와 행렬 길이만 확인
    final int outsideCount =
        AlignKernels.isUsable &&
            m.length >= 9 &&
            AlignKernelBounds.holds(from, source.width, source.height)
        ? AlignKernels.warp(
            from,
            source.width,
            source.height,
            Float64List.fromList(m),
            left,
            top,
            width,
            height,
            pixels,
            outside,
          )
        : _warpInDart(source, m, left, top, width, height, pixels, outside);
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

  /// C 코드가 없을 때: 화소마다 좌표 변환 > 이중 선형 (밖 화소 수 반환)
  static int _warpInDart(
    GrayFrame source,
    List<double> m,
    int left,
    int top,
    int width,
    int height,
    Uint8List pixels,
    Uint8List outside,
  ) {
    final Uint8List from = source.pixels;
    // 행렬 값·행마다 같은 곱은 반복 밖에서 한 번 (식과 연산 순서는 그대로: 결과 비트 동일)
    final double m0 = m[0], m1 = m[1], m2 = m[2], m3 = m[3], m4 = m[4];
    final double m5 = m[5], m6 = m[6], m7 = m[7], m8 = m[8];
    final int sourceWidth = source.width;
    final int lastU = source.width - 1, lastV = source.height - 1;
    int outsideCount = 0;
    for (int row = 0; row < height; row++) {
      final double y = (top + row).toDouble();
      final double m1y = m1 * y, m4y = m4 * y, m7y = m7 * y;
      final int rowStart = row * width;
      for (int column = 0; column < width; column++) {
        final double x = (left + column).toDouble();
        final double w = m6 * x + m7y + m8;
        final double u = (m0 * x + m1y + m2) / w;
        final double v = (m3 * x + m4y + m5) / w;
        if (u < 0 || v < 0 || u >= lastU || v >= lastV) {
          outside[rowStart + column] = 1;
          outsideCount++;
          continue;
        }
        final int wholeU = u.floor(), wholeV = v.floor();
        final double partU = u - wholeU, partV = v - wholeV;
        final double restU = 1 - partU, restV = 1 - partV;
        final int index = wholeV * sourceWidth + wholeU;
        pixels[rowStart + column] =
            (from[index] * restU * restV +
                    from[index + 1] * partU * restV +
                    from[index + sourceWidth] * restU * partV +
                    from[index + sourceWidth + 1] * partU * partV)
                .round();
      }
    }
    return outsideCount;
  }

  /// 정사각 평균 축소
  static GrayFrame shrink(GrayFrame source, int factor) {
    final int width = source.width ~/ factor, height = source.height ~/ factor;
    final Uint8List pixels = Uint8List(width * height);
    if (AlignKernels.isUsable &&
        AlignKernelBounds.canShrink(
          source: source.pixels,
          sourceWidth: source.width,
          width: width,
          height: height,
          factor: factor,
        )) {
      AlignKernels.shrink(
        source.pixels,
        source.width,
        width,
        height,
        factor,
        pixels,
      );
    } else {
      _shrinkInDart(source, width, height, factor, pixels);
    }
    return GrayFrame(
      width: width,
      height: height,
      pixels: pixels,
      timeSeconds: source.timeSeconds,
    );
  }

  /// C 코드가 없을 때의 축소
  static void _shrinkInDart(
    GrayFrame source,
    int width,
    int height,
    int factor,
    Uint8List pixels,
  ) {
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
  }
}
