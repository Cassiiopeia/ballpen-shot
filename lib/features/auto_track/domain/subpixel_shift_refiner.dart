import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
import 'gray_frame.dart';

/// 정수 이동량 > 소수점 보정: 밝기 기울기 최소제곱 반복 (차이가 큰 화소는 움직이는 물체로 보고 제외)
abstract final class SubpixelShiftRefiner {
  static const int iterationCount = 4;
  // 이보다 크게 다른 화소는 제외 (회색 단계)
  static const double maximumDifference = 30;
  // 정수 이동에서 벗어날 수 있는 최대 보정 (px)
  static const double maximumCorrection = 1;

  static ({double x, double y}) refine({
    required GrayFrame previous,
    required GrayFrame current,
    required Uint8List previousMask,
    required Uint8List currentMask,
    required int shiftX,
    required int shiftY,
    required int sampleStride,
  }) {
    final Uint8List from = previous.pixels, to = current.pixels;
    final int width = previous.width, height = previous.height;
    if (AlignKernels.isUsable &&
        sampleStride >= 1 &&
        current.width == width &&
        current.height == height &&
        AlignKernelBounds.holds(from, width, height) &&
        AlignKernelBounds.holds(to, width, height) &&
        AlignKernelBounds.holds(previousMask, width, height) &&
        AlignKernelBounds.holds(currentMask, width, height)) {
      final Float64List shift = Float64List(2);
      AlignKernels.refine(
        from,
        to,
        previousMask,
        currentMask,
        width,
        height,
        shiftX,
        shiftY,
        sampleStride,
        shift,
      );
      return (x: shift[0], y: shift[1]);
    }
    double x = shiftX.toDouble(), y = shiftY.toDouble();
    for (int iteration = 0; iteration < iterationCount; iteration++) {
      final int wholeX = x.floor(), wholeY = y.floor();
      final double partX = x - wholeX, partY = y - wholeY;
      final double topLeft = (1 - partX) * (1 - partY);
      final double topRight = partX * (1 - partY);
      final double bottomLeft = (1 - partX) * partY;
      final double bottomRight = partX * partY;
      double xx = 0, xy = 0, yy = 0, xe = 0, ye = 0;
      for (int row = 1; row < height - 1; row += sampleStride) {
        final int targetRow = row + wholeY;
        if (targetRow < 0 || targetRow >= height - 1) continue;
        for (int column = 1; column < width - 1; column += sampleStride) {
          final int targetColumn = column + wholeX;
          if (targetColumn < 0 || targetColumn >= width - 1) continue;
          final int index = row * width + column;
          final int target = targetRow * width + targetColumn;
          if (previousMask[index] != 0 || currentMask[target] != 0) continue;
          final double difference =
              to[target] * topLeft +
              to[target + 1] * topRight +
              to[target + width] * bottomLeft +
              to[target + width + 1] * bottomRight -
              from[index];
          if (difference.abs() > maximumDifference) continue;
          final double slopeX = (from[index + 1] - from[index - 1]) / 2;
          final double slopeY = (from[index + width] - from[index - width]) / 2;
          xx += slopeX * slopeX;
          xy += slopeX * slopeY;
          yy += slopeY * slopeY;
          xe += slopeX * difference;
          ye += slopeY * difference;
        }
      }
      final double determinant = xx * yy - xy * xy;
      if (determinant <= 0) break;
      x = (x - (yy * xe - xy * ye) / determinant).clamp(
        shiftX - maximumCorrection,
        shiftX + maximumCorrection,
      );
      y = (y - (xx * ye - xy * xe) / determinant).clamp(
        shiftY - maximumCorrection,
        shiftY + maximumCorrection,
      );
    }
    return (x: x, y: y);
  }
}
