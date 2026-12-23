import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
import 'gray_frame.dart';
import 'subpixel_shift_refiner.dart';

/// 두 장 사이 이동량(px): 앞 장 좌표 + 이동 = 뒤 장 좌표
typedef PlaneShift = ({double x, double y});

/// 정렬용 단계별 축소 평면 (0: 원본, 단계마다 절반)과 같은 크기의 제외 표시(1: 제외), 단계별 제외 화소 유무
class ShiftPyramid {
  ShiftPyramid._(this.planes, this.masks, this.hasExcludedPixelsByLevel);

  factory ShiftPyramid.build(GrayFrame frame, Uint8List? excludedMask) {
    final List<GrayFrame> planes = <GrayFrame>[frame];
    final List<Uint8List> masks = <Uint8List>[
      excludedMask ?? Uint8List(frame.pixels.length),
    ];
    final List<bool> hasExcludedPixelsByLevel = <bool>[
      excludedMask != null && excludedMask.any((int flag) => flag != 0),
    ];
    for (int level = 1; level < levelCount; level++) {
      final GrayFrame finer = planes.last;
      final Uint8List finerMask = masks.last;
      final int width = finer.width ~/ 2, height = finer.height ~/ 2;
      final Uint8List pixels = Uint8List(width * height);
      final Uint8List mask = Uint8List(width * height);
      // 출력 버퍼는 위에서 같은 크기로 만듦: 읽는 2x2 칸만 확인
      final int excludedFlags =
          AlignKernels.isUsable &&
              AlignKernelBounds.holds(finer.pixels, finer.width, height * 2) &&
              AlignKernelBounds.holds(finerMask, finer.width, height * 2)
          ? AlignKernels.halve(
              finer.pixels,
              finerMask,
              finer.width,
              width,
              height,
              pixels,
              mask,
            )
          : _halveInDart(finer, finerMask, width, height, pixels, mask);
      planes.add(
        GrayFrame(
          width: width,
          height: height,
          pixels: pixels,
          timeSeconds: frame.timeSeconds,
        ),
      );
      masks.add(mask);
      hasExcludedPixelsByLevel.add(excludedFlags != 0);
    }
    return ShiftPyramid._(planes, masks, hasExcludedPixelsByLevel);
  }

  static const int levelCount = 3;

  /// C 코드가 없을 때의 반 축소 (반환: 전체 제외 표시 OR)
  static int _halveInDart(
    GrayFrame finer,
    Uint8List finerMask,
    int width,
    int height,
    Uint8List pixels,
    Uint8List mask,
  ) {
    int excludedFlags = 0;
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        final int source = row * 2 * finer.width + column * 2;
        final int below = source + finer.width;
        pixels[row * width + column] =
            (finer.pixels[source] +
                finer.pixels[source + 1] +
                finer.pixels[below] +
                finer.pixels[below + 1] +
                2) >>
            2;
        final int flag =
            finerMask[source] |
            finerMask[source + 1] |
            finerMask[below] |
            finerMask[below + 1];
        mask[row * width + column] = flag;
        excludedFlags |= flag;
      }
    }
    return excludedFlags;
  }

  final List<GrayFrame> planes;
  final List<Uint8List> masks;
  // 단계마다 제외 화소가 하나라도 있는지 (둘 다 없으면 비교 화소 수가 겹침 크기로 정해짐)
  final List<bool> hasExcludedPixelsByLevel;
}

/// 평행 이동 추정: 시작 이동량에서 거친 단계부터 내리막 탐색 > 마지막 단계 소수점 보정
/// 위상 상관 대신 상한을 둔 절대차: 움직이는 물체의 큰 차이는 상한까지만 셈
abstract final class PlaneShiftEstimator {
  // 화소 하나의 차이 상한 (회색 단계)
  static const int maximumPixelDifference = 40;
  // 단계마다 내리막을 따라 옮기는 최대 횟수
  static const int maximumDescentSteps = 6;
  // 가장 세밀한 단계의 비교 화소 간격 (px)
  static const int finestSampleStride = 2;
  // 내리막 탐색이 닿는 시작점 둘레 (옮기기 최대 횟수 + 이웃 1칸)와 잰 값 표 한 변
  static const int _visitReach = maximumDescentSteps + 1;
  static const int _visitSide = _visitReach * 2 + 1;

  /// start는 이웃 프레임에서 구한 이동량 (기준 장 좌표 + 이동 = 대상 장 좌표)
  static PlaneShift estimate(
    ShiftPyramid reference,
    ShiftPyramid target, {
    PlaneShift start = (x: 0, y: 0),
  }) {
    final int coarsest = ShiftPyramid.levelCount - 1;
    int shiftX = (start.x / (1 << coarsest)).round();
    int shiftY = (start.y / (1 << coarsest)).round();
    for (int level = coarsest; level >= 0; level--) {
      final int scale = level == coarsest ? 1 : 2;
      (shiftX, shiftY) = _descend(
        reference,
        target,
        level,
        shiftX * scale,
        shiftY * scale,
      );
    }
    return SubpixelShiftRefiner.refine(
      previous: reference.planes.first,
      current: target.planes.first,
      previousMask: reference.masks.first,
      currentMask: target.masks.first,
      shiftX: shiftX,
      shiftY: shiftY,
      sampleStride: finestSampleStride,
    );
  }

  static (int, int) _descend(
    ShiftPyramid previous,
    ShiftPyramid current,
    int level,
    int startX,
    int startY,
  ) {
    int shiftX = startX, shiftY = startY;
    // 이미 잰 위치의 차이 (옮긴 뒤 겹치는 이웃은 다시 재지 않음: 같은 값이라 결과 같음)
    // 그때 최선 이상으로 판명돼 중간에 멈춘 위치는 무한대로 기록 (최선은 줄기만 해서 이후 비교 결과도 같음)
    final Float64List costs = Float64List(_visitSide * _visitSide)
      ..fillRange(0, _visitSide * _visitSide, double.nan);
    double costAt(int x, int y, double stopAtOrAbove) {
      final int slot =
          (y - startY + _visitReach) * _visitSide + x - startX + _visitReach;
      final double known = costs[slot];
      if (!known.isNaN) return known;
      return costs[slot] = _cost(
        previous,
        current,
        level,
        x,
        y,
        stopAtOrAbove: stopAtOrAbove,
      );
    }

    double best = costAt(shiftX, shiftY, double.infinity);
    for (int step = 0; step < maximumDescentSteps; step++) {
      final int fromX = shiftX, fromY = shiftY;
      for (int y = fromY - 1; y <= fromY + 1; y++) {
        for (int x = fromX - 1; x <= fromX + 1; x++) {
          if (x == fromX && y == fromY) continue;
          final double cost = costAt(x, y, best);
          if (cost < best) {
            best = cost;
            shiftX = x;
            shiftY = y;
          }
        }
      }
      if (shiftX == fromX && shiftY == fromY) break;
    }
    return (shiftX, shiftY);
  }

  /// 겹치는 영역의 화소당 평균 차이 (제외 화소는 빼고, 남는 것이 없으면 무한대)
  /// 제외 화소가 없으면 비교 화소 수를 미리 알아, 줄마다 지금까지 합만으로 stopAtOrAbove 이상이 확실하면 무한대로 멈춤
  static double _cost(
    ShiftPyramid previous,
    ShiftPyramid current,
    int level,
    int shiftX,
    int shiftY, {
    required double stopAtOrAbove,
  }) {
    final GrayFrame from = previous.planes[level], to = current.planes[level];
    final Uint8List fromPixels = from.pixels, toPixels = to.pixels;
    final Uint8List fromMask = previous.masks[level];
    final Uint8List toMask = current.masks[level];
    final int width = from.width, height = from.height;
    final int left = shiftX < 0 ? -shiftX : 0;
    final int right = shiftX > 0 ? width - shiftX : width;
    final int top = shiftY < 0 ? -shiftY : 0;
    final int bottom = shiftY > 0 ? height - shiftY : height;
    final int stride = level == 0 ? finestSampleStride : 1;
    if (AlignKernels.isUsable &&
        to.width == width &&
        AlignKernelBounds.canCompare(
          fromLength: fromPixels.length < fromMask.length
              ? fromPixels.length
              : fromMask.length,
          toLength: toPixels.length < toMask.length
              ? toPixels.length
              : toMask.length,
          width: width,
          span: (left: left, right: right, top: top, bottom: bottom),
          shiftX: shiftX,
          shiftY: shiftY,
          stride: stride,
        )) {
      return _costInC(
        previous,
        current,
        level,
        (left: left, right: right, top: top, bottom: bottom),
        shiftX: shiftX,
        shiftY: shiftY,
        stride: stride,
        stopAtOrAbove: stopAtOrAbove,
      );
    }
    if (!previous.hasExcludedPixelsByLevel[level] &&
        !current.hasExcludedPixelsByLevel[level]) {
      return _costWithoutExclusions(
        fromPixels,
        toPixels,
        width: width,
        span: (left: left, right: right, top: top, bottom: bottom),
        shiftX: shiftX,
        shiftY: shiftY,
        stride: stride,
        stopAtOrAbove: stopAtOrAbove,
      );
    }
    int sum = 0, count = 0;
    for (int row = top; row < bottom; row += stride) {
      int index = row * width + left;
      int target = (row + shiftY) * width + left + shiftX;
      for (
        int column = left;
        column < right;
        column += stride, index += stride, target += stride
      ) {
        if (fromMask[index] != 0 || toMask[target] != 0) continue;
        int difference = fromPixels[index] - toPixels[target];
        if (difference < 0) difference = -difference;
        sum += difference > maximumPixelDifference
            ? maximumPixelDifference
            : difference;
        count++;
      }
    }
    return count == 0 ? double.infinity : sum / count;
  }

  /// 제외 화소 없는 평균 차이: 화소 수 = 겹침 크기 (합·순서는 _cost 와 같아 결과 비트 동일)
  /// 줄마다 지금까지 합 / 전체 화소 수 >= stopAtOrAbove 면 끝까지 더해도 그 이상이라 무한대 반환
  /// _cost 의 C 계산 (#509): 제외 화소가 없으면 중간에 멈추는 쪽
  static double _costInC(
    ShiftPyramid previous,
    ShiftPyramid current,
    int level,
    ({int left, int right, int top, int bottom}) span, {
    required int shiftX,
    required int shiftY,
    required int stride,
    required double stopAtOrAbove,
  }) {
    final Uint8List fromPixels = previous.planes[level].pixels;
    final Uint8List toPixels = current.planes[level].pixels;
    final int width = previous.planes[level].width;
    if (!previous.hasExcludedPixelsByLevel[level] &&
        !current.hasExcludedPixelsByLevel[level]) {
      return AlignKernels.cost(
        fromPixels,
        toPixels,
        width,
        span.left,
        span.right,
        span.top,
        span.bottom,
        shiftX,
        shiftY,
        stride,
        stopAtOrAbove,
      );
    }
    return AlignKernels.costExcluded(
      fromPixels,
      toPixels,
      previous.masks[level],
      current.masks[level],
      width,
      span.left,
      span.right,
      span.top,
      span.bottom,
      shiftX,
      shiftY,
      stride,
    );
  }

  static double _costWithoutExclusions(
    Uint8List fromPixels,
    Uint8List toPixels, {
    required int width,
    required ({int left, int right, int top, int bottom}) span,
    required int shiftX,
    required int shiftY,
    required int stride,
    required double stopAtOrAbove,
  }) {
    final int columnCount = span.right > span.left
        ? (span.right - span.left + stride - 1) ~/ stride
        : 0;
    final int rowCount = span.bottom > span.top
        ? (span.bottom - span.top + stride - 1) ~/ stride
        : 0;
    final int count = columnCount * rowCount;
    if (count == 0) return double.infinity;
    int sum = 0;
    for (int row = span.top; row < span.bottom; row += stride) {
      int index = row * width + span.left;
      int target = (row + shiftY) * width + span.left + shiftX;
      for (
        int column = span.left;
        column < span.right;
        column += stride, index += stride, target += stride
      ) {
        int difference = fromPixels[index] - toPixels[target];
        if (difference < 0) difference = -difference;
        sum += difference > maximumPixelDifference
            ? maximumPixelDifference
            : difference;
      }
      if (sum / count >= stopAtOrAbove) return double.infinity;
    }
    return sum / count;
  }
}
