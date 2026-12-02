import 'dart:math' as math;
import 'dart:typed_data';

/// 회색 영상 연산: 사각 열림, 3x3 흐림, 마스크 3x3 열림, 차이 중앙값
abstract final class GrayImageOperations {
  /// 한 변 (2*radius+1) 사각 열림: 최소 > 최대. 그보다 작은 밝은 물체가 지워진 배경
  static Uint8List openWithSquare(
    Uint8List source,
    int width,
    int height,
    int radius,
  ) {
    final Uint8List first = Uint8List(source.length);
    final Uint8List second = Uint8List(source.length);
    _slideExtreme(source, first, width, height, radius, true, true);
    _slideExtreme(first, second, width, height, radius, false, true);
    _slideExtreme(second, first, width, height, radius, true, false);
    _slideExtreme(first, second, width, height, radius, false, false);
    return second;
  }

  /// 한 방향으로 창 안 최소(또는 최대)값
  static void _slideExtreme(
    Uint8List source,
    Uint8List target,
    int width,
    int height,
    int radius,
    bool isHorizontal,
    bool isMinimum,
  ) {
    final int stride = isHorizontal ? 1 : width;
    final int lineCount = isHorizontal ? height : width;
    final int lineLength = isHorizontal ? width : height;
    for (int line = 0; line < lineCount; line++) {
      final int lineStart = isHorizontal ? line * width : line;
      for (int position = 0; position < lineLength; position++) {
        final int from = math.max(position - radius, 0);
        final int to = math.min(position + radius, lineLength - 1);
        int extreme = source[lineStart + from * stride];
        for (int neighbor = from + 1; neighbor <= to; neighbor++) {
          final int value = source[lineStart + neighbor * stride];
          if (isMinimum ? value < extreme : value > extreme) extreme = value;
        }
        target[lineStart + position * stride] = extreme;
      }
    }
  }

  /// 3x3 가우시안 흐림 (가중치 1-2-1, 가장자리는 원본)
  static Uint8List blurThreeByThree(Uint8List source, int width, int height) {
    final Uint8List blurred = Uint8List.fromList(source);
    for (int row = 1; row < height - 1; row++) {
      for (int column = 1; column < width - 1; column++) {
        final int center = row * width + column;
        final int above = center - width;
        final int below = center + width;
        blurred[center] =
            (source[above - 1] +
                2 * source[above] +
                source[above + 1] +
                2 * source[center - 1] +
                4 * source[center] +
                2 * source[center + 1] +
                source[below - 1] +
                2 * source[below] +
                source[below + 1] +
                8) >>
            4;
      }
    }
    return blurred;
  }

  /// 0/1 마스크 3x3 열림: 침식 > 팽창. 2픽셀 이하 굵기의 선 제거
  static Uint8List openMaskThreeByThree(Uint8List mask, int width, int height) {
    final Uint8List eroded = _spreadMask(mask, width, height, true);
    return _spreadMask(eroded, width, height, false);
  }

  /// 침식(이웃 9칸 모두 1) 또는 팽창(하나라도 1). 영상 밖은 침식에 영향 없음
  static Uint8List _spreadMask(
    Uint8List mask,
    int width,
    int height,
    bool isErosion,
  ) {
    final Uint8List spread = Uint8List(mask.length);
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        bool hasSet = false;
        bool hasUnset = false;
        for (int rowStep = -1; rowStep <= 1; rowStep++) {
          final int neighborRow = row + rowStep;
          if (neighborRow < 0 || neighborRow >= height) continue;
          for (int columnStep = -1; columnStep <= 1; columnStep++) {
            final int neighborColumn = column + columnStep;
            if (neighborColumn < 0 || neighborColumn >= width) continue;
            if (mask[neighborRow * width + neighborColumn] != 0) {
              hasSet = true;
            } else {
              hasUnset = true;
            }
          }
        }
        spread[row * width + column] =
            (isErosion ? !hasUnset && hasSet : hasSet) ? 1 : 0;
      }
    }
    return spread;
  }

  /// 두 영상 화소 차이 절댓값의 중앙값
  static double medianAbsoluteDifference(Uint8List first, Uint8List second) {
    final Int32List histogram = Int32List(256);
    for (int pixelIndex = 0; pixelIndex < first.length; pixelIndex++) {
      histogram[(first[pixelIndex] - second[pixelIndex]).abs()]++;
    }
    final int halfCount = first.length ~/ 2;
    int cumulativeCount = 0;
    for (int difference = 0; difference < histogram.length; difference++) {
      cumulativeCount += histogram[difference];
      if (cumulativeCount > halfCount) return difference.toDouble();
    }
    return 0;
  }
}
