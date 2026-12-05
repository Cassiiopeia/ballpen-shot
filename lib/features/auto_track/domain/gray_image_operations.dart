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

  /// 한 방향으로 창 안 최소(또는 최대)값. 창 크기와 무관하게 화소당 비교 약 3회 (van Herk 방식)
  /// 줄을 창 크기 묶음으로 나눠 묶음 안 앞쪽 누적값과 뒤쪽 누적값을 만들고 둘을 합침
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
    final int windowSize = 2 * radius + 1;
    // 영상 밖은 결과에 영향이 없는 값으로 채움
    final int neutralValue = isMinimum ? 255 : 0;
    final int paddedLength =
        ((lineLength + 2 * radius + windowSize - 1) ~/ windowSize) * windowSize;
    final Uint8List padded = Uint8List(paddedLength);
    final Uint8List forward = Uint8List(paddedLength);
    final Uint8List backward = Uint8List(paddedLength);
    for (int line = 0; line < lineCount; line++) {
      final int lineStart = isHorizontal ? line * width : line;
      padded.fillRange(0, paddedLength, neutralValue);
      for (int position = 0; position < lineLength; position++) {
        padded[radius + position] = source[lineStart + position * stride];
      }
      for (int index = 0; index < paddedLength; index++) {
        final int pixelBrightness = padded[index];
        if (index % windowSize == 0) {
          forward[index] = pixelBrightness;
        } else {
          final int previous = forward[index - 1];
          forward[index] =
              (isMinimum
                  ? pixelBrightness < previous
                  : pixelBrightness > previous)
              ? pixelBrightness
              : previous;
        }
      }
      for (int index = paddedLength - 1; index >= 0; index--) {
        final int pixelBrightness = padded[index];
        if (index % windowSize == windowSize - 1 || index == paddedLength - 1) {
          backward[index] = pixelBrightness;
        } else {
          final int next = backward[index + 1];
          backward[index] =
              (isMinimum ? pixelBrightness < next : pixelBrightness > next)
              ? pixelBrightness
              : next;
        }
      }
      for (int position = 0; position < lineLength; position++) {
        // 창 = padded[position .. position + 2*radius]
        final int fromStart = backward[position];
        final int toEnd = forward[position + 2 * radius];
        target[lineStart + position * stride] =
            (isMinimum ? fromStart < toEnd : fromStart > toEnd)
            ? fromStart
            : toEnd;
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
    final Uint8List eroded = _spreadMask(
      _spreadMask(mask, width, height, true, true),
      width,
      height,
      false,
      true,
    );
    return _spreadMask(
      _spreadMask(eroded, width, height, true, false),
      width,
      height,
      false,
      false,
    );
  }

  /// 0/1 마스크 한 변 (2*radius+1) 사각 팽창 (3칸 팽창을 가로·세로 radius 번)
  static Uint8List dilateMask(
    Uint8List mask,
    int width,
    int height,
    int radius,
  ) {
    Uint8List dilated = mask;
    for (int round = 0; round < radius; round++) {
      dilated = _spreadMask(
        _spreadMask(dilated, width, height, true, false),
        width,
        height,
        false,
        false,
      );
    }
    return dilated;
  }

  /// 한 방향 3칸 침식(셋 다 1) 또는 팽창(하나라도 1). 영상 밖 칸은 없는 것으로 봄
  static Uint8List _spreadMask(
    Uint8List mask,
    int width,
    int height,
    bool isHorizontal,
    bool isErosion,
  ) {
    final Uint8List spread = Uint8List(mask.length);
    final int stride = isHorizontal ? 1 : width;
    final int lineLength = isHorizontal ? width : height;
    for (int pixelIndex = 0; pixelIndex < mask.length; pixelIndex++) {
      final int position = isHorizontal
          ? pixelIndex % width
          : pixelIndex ~/ width;
      final int center = mask[pixelIndex];
      final int before = position > 0 ? mask[pixelIndex - stride] : center;
      final int after = position < lineLength - 1
          ? mask[pixelIndex + stride]
          : center;
      spread[pixelIndex] = isErosion
          ? (before & center & after)
          : (before | center | after);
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
