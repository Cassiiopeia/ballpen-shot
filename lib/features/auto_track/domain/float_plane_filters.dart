import 'dart:math' as math;
import 'dart:typed_data';

/// 실수 평면(행 우선) 필터: sigma 1 흐림, 상자 근사 가우시안, 3x3 최댓값, 블록 평균 축소, 쌍선형 확대
/// 가장자리는 가장 가까운 화소 복제
abstract final class FloatPlaneFilters {
  // 상자 근사 가우시안 반복 횟수
  static const int boxPassCount = 3;

  /// sigma 1 가우시안: 이항 커널 (1 4 6 4 1)/16 가로·세로 (분산 정확히 1)
  static Float32List blurSigmaOne(Float32List source, int width, int height) {
    final Float32List horizontal = Float32List(source.length);
    for (int row = 0; row < height; row++) {
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        final int left = column >= 1 ? column - 1 : 0;
        final int farLeft = column >= 2 ? column - 2 : 0;
        final int right = column < width - 1 ? column + 1 : width - 1;
        final int farRight = column < width - 2 ? column + 2 : width - 1;
        horizontal[start + column] =
            (source[start + farLeft] +
                source[start + farRight] +
                4 * (source[start + left] + source[start + right]) +
                6 * source[start + column]) /
            16;
      }
    }
    final Float32List blurred = Float32List(source.length);
    for (int row = 0; row < height; row++) {
      final int above = (row >= 1 ? row - 1 : 0) * width;
      final int farAbove = (row >= 2 ? row - 2 : 0) * width;
      final int below = (row < height - 1 ? row + 1 : height - 1) * width;
      final int farBelow = (row < height - 2 ? row + 2 : height - 1) * width;
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        blurred[start + column] =
            (horizontal[farAbove + column] +
                horizontal[farBelow + column] +
                4 * (horizontal[above + column] + horizontal[below + column]) +
                6 * horizontal[start + column]) /
            16;
      }
    }
    return blurred;
  }

  /// 상자 평균 3회로 근사한 가우시안 (큰 sigma용, 화소당 비용이 sigma와 무관)
  static Float32List boxGaussian(
    Float32List source,
    int width,
    int height,
    double sigma,
  ) {
    Float32List plane = source;
    for (final int boxWidth in _boxWidths(sigma)) {
      final int radius = boxWidth ~/ 2;
      if (radius == 0) continue;
      plane = _boxVertical(
        _boxHorizontal(plane, width, height, radius),
        width,
        height,
        radius,
      );
    }
    return plane;
  }

  /// 3x3 최댓값 (팽창)
  static Float32List dilateThreeByThree(
    Float32List source,
    int width,
    int height,
  ) {
    final Float32List horizontal = Float32List(source.length);
    for (int row = 0; row < height; row++) {
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        final int index = start + column;
        horizontal[index] = math.max(
          source[index],
          math.max(
            source[column > 0 ? index - 1 : index],
            source[column < width - 1 ? index + 1 : index],
          ),
        );
      }
    }
    final Float32List dilated = Float32List(source.length);
    for (int row = 0; row < height; row++) {
      final int above = math.max(row - 1, 0) * width;
      final int below = math.min(row + 1, height - 1) * width;
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        dilated[start + column] = math.max(
          horizontal[start + column],
          math.max(horizontal[above + column], horizontal[below + column]),
        );
      }
    }
    return dilated;
  }

  /// 배수 x 배수 블록 평균 축소 (끝의 덜 찬 블록은 있는 화소만 평균)
  static Float32List shrinkMean(
    Float32List source,
    int width,
    int height,
    int factor,
  ) {
    final int smallWidth = (width + factor - 1) ~/ factor;
    final int smallHeight = (height + factor - 1) ~/ factor;
    final Float32List sums = Float32List(smallWidth * smallHeight);
    final Int32List counts = Int32List(smallWidth * smallHeight);
    for (int row = 0; row < height; row++) {
      final int smallStart = (row ~/ factor) * smallWidth;
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        final int smallIndex = smallStart + column ~/ factor;
        sums[smallIndex] += source[start + column];
        counts[smallIndex]++;
      }
    }
    for (int index = 0; index < sums.length; index++) {
      sums[index] /= counts[index];
    }
    return sums;
  }

  /// shrinkMean 결과 > 원래 크기 (화소 중심 기준 쌍선형, 열 위치·비율은 표로 한 번 계산)
  static Float32List enlargeBilinear(
    Float32List small,
    int factor,
    int width,
    int height,
  ) {
    final int smallWidth = (width + factor - 1) ~/ factor;
    final int smallHeight = (height + factor - 1) ~/ factor;
    final Int32List lefts = Int32List(width), rights = Int32List(width);
    final Float32List columnParts = Float32List(width);
    for (int column = 0; column < width; column++) {
      final double x = math.min(
        math.max((column + 0.5) / factor - 0.5, 0.0),
        smallWidth - 1.0,
      );
      lefts[column] = x.toInt();
      rights[column] = math.min(lefts[column] + 1, smallWidth - 1);
      columnParts[column] = x - lefts[column];
    }
    final Float32List enlarged = Float32List(width * height);
    for (int row = 0; row < height; row++) {
      final double y = math.min(
        math.max((row + 0.5) / factor - 0.5, 0.0),
        smallHeight - 1.0,
      );
      final int top = y.toInt();
      final int bottom = math.min(top + 1, smallHeight - 1);
      final double partY = y - top;
      final int topStart = top * smallWidth, bottomStart = bottom * smallWidth;
      final int start = row * width;
      for (int column = 0; column < width; column++) {
        final double partX = columnParts[column];
        final double upper =
            small[topStart + lefts[column]] +
            (small[topStart + rights[column]] -
                    small[topStart + lefts[column]]) *
                partX;
        final double lower =
            small[bottomStart + lefts[column]] +
            (small[bottomStart + rights[column]] -
                    small[bottomStart + lefts[column]]) *
                partX;
        enlarged[start + column] = upper + (lower - upper) * partY;
      }
    }
    return enlarged;
  }

  /// sigma > 상자 너비 3개 (Kovesi: 작은 홀수 너비 m회 + 큰 너비 나머지)
  static List<int> _boxWidths(double sigma) {
    final double idealWidth = math.sqrt(12 * sigma * sigma / boxPassCount + 1);
    int lowerWidth = idealWidth.floor();
    if (lowerWidth.isEven) lowerWidth--;
    final int upperWidth = lowerWidth + 2;
    final int lowerCount = math.min(
      boxPassCount,
      math.max(
        0,
        ((12 * sigma * sigma -
                    boxPassCount * lowerWidth * lowerWidth -
                    4 * boxPassCount * lowerWidth -
                    3 * boxPassCount) /
                (-4 * lowerWidth - 4))
            .round(),
      ),
    );
    return <int>[
      for (int pass = 0; pass < boxPassCount; pass++)
        pass < lowerCount ? lowerWidth : upperWidth,
    ];
  }

  /// 가로 상자 평균 (누적합, 가장자리 복제)
  static Float32List _boxHorizontal(
    Float32List source,
    int width,
    int height,
    int radius,
  ) {
    final Float32List averaged = Float32List(source.length);
    final double scale = 1 / (2 * radius + 1);
    for (int row = 0; row < height; row++) {
      final int start = row * width;
      double sum = 0;
      for (int offset = -radius; offset <= radius; offset++) {
        sum += source[start + math.min(math.max(offset, 0), width - 1)];
      }
      for (int column = 0; column < width; column++) {
        averaged[start + column] = sum * scale;
        sum +=
            source[start + math.min(column + radius + 1, width - 1)] -
            source[start + math.max(column - radius, 0)];
      }
    }
    return averaged;
  }

  /// 세로 상자 평균 (열 누적합 한 줄씩, 가장자리 복제)
  static Float32List _boxVertical(
    Float32List source,
    int width,
    int height,
    int radius,
  ) {
    final Float32List averaged = Float32List(source.length);
    final Float64List sums = Float64List(width);
    final double scale = 1 / (2 * radius + 1);
    for (int offset = -radius; offset <= radius; offset++) {
      final int start = math.min(math.max(offset, 0), height - 1) * width;
      for (int column = 0; column < width; column++) {
        sums[column] += source[start + column];
      }
    }
    for (int row = 0; row < height; row++) {
      final int start = row * width;
      final int entering = math.min(row + radius + 1, height - 1) * width;
      final int leaving = math.max(row - radius, 0) * width;
      for (int column = 0; column < width; column++) {
        averaged[start + column] = sums[column] * scale;
        sums[column] += source[entering + column] - source[leaving + column];
      }
    }
    return averaged;
  }
}
