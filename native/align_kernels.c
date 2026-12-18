// 화면 정렬 핫루프 (#509): 프레임 변환(bs_warp), 이동량 비교(bs_cost, bs_cost_excluded)
// 식·연산 순서는 frame_warper.dart·plane_shift_estimator.dart 와 같음, -ffp-contract=off 로 결과 비트 동일 (hook/build.dart)
#include <math.h>
#include <stdint.h>

int32_t bs_warp(const uint8_t *from, int32_t sourceWidth, int32_t sourceHeight, const double *m,
                int32_t left, int32_t top, int32_t width, int32_t height,
                uint8_t *pixels, uint8_t *outside) {
  const double m0 = m[0], m1 = m[1], m2 = m[2], m3 = m[3], m4 = m[4], m5 = m[5], m6 = m[6], m7 = m[7], m8 = m[8];
  const int32_t lastU = sourceWidth - 1, lastV = sourceHeight - 1;
  int32_t outsideCount = 0;
  for (int32_t row = 0; row < height; row++) {
    const double y = (double)(top + row);
    const double m1y = m1 * y, m4y = m4 * y, m7y = m7 * y;
    const int32_t rowStart = row * width;
    for (int32_t column = 0; column < width; column++) {
      const double x = (double)(left + column);
      const double w = m6 * x + m7y + m8;
      const double u = (m0 * x + m1y + m2) / w;
      const double v = (m3 * x + m4y + m5) / w;
      // 좌표가 수가 아닌 경우(NaN)도 밖
      if (!(u >= 0 && v >= 0 && u < lastU && v < lastV)) {
        outside[rowStart + column] = 1;
        outsideCount++;
        continue;
      }
      const int32_t wholeU = (int32_t)u, wholeV = (int32_t)v;
      const double partU = u - wholeU, partV = v - wholeV;
      const double restU = 1 - partU, restV = 1 - partV;
      const int32_t index = wholeV * sourceWidth + wholeU;
      pixels[rowStart + column] = (uint8_t)round(from[index] * restU * restV + from[index + 1] * partU * restV +
          from[index + sourceWidth] * restU * partV + from[index + sourceWidth + 1] * partU * partV);
    }
  }
  return outsideCount;
}

// PlaneShiftEstimator.maximumPixelDifference 와 같은 값
#define MAX_DIFFERENCE 40
static inline int32_t clamped(int32_t a, int32_t b) {
  int32_t d = a - b;
  if (d < 0) d = -d;
  return d > MAX_DIFFERENCE ? MAX_DIFFERENCE : d;
}

double bs_cost_excluded(const uint8_t *fromPixels, const uint8_t *toPixels, const uint8_t *fromMask,
                        const uint8_t *toMask, int32_t width, int32_t left, int32_t right, int32_t top,
                        int32_t bottom, int32_t shiftX, int32_t shiftY, int32_t stride) {
  int64_t sum = 0, count = 0;
  for (int32_t row = top; row < bottom; row += stride) {
    int32_t index = row * width + left, target = (row + shiftY) * width + left + shiftX;
    for (int32_t column = left; column < right; column += stride, index += stride, target += stride) {
      if (fromMask[index] != 0 || toMask[target] != 0) continue;
      sum += clamped(fromPixels[index], toPixels[target]);
      count++;
    }
  }
  return count == 0 ? INFINITY : (double)sum / (double)count;
}

double bs_cost(const uint8_t *fromPixels, const uint8_t *toPixels, int32_t width, int32_t left, int32_t right,
               int32_t top, int32_t bottom, int32_t shiftX, int32_t shiftY, int32_t stride, double stopAtOrAbove) {
  const int64_t columnCount = right > left ? (right - left + stride - 1) / stride : 0;
  const int64_t rowCount = bottom > top ? (bottom - top + stride - 1) / stride : 0;
  const int64_t count = columnCount * rowCount;
  if (count == 0) return INFINITY;
  int64_t sum = 0;
  for (int32_t row = top; row < bottom; row += stride) {
    int32_t index = row * width + left, target = (row + shiftY) * width + left + shiftX;
    for (int32_t column = left; column < right; column += stride, index += stride, target += stride) {
      sum += clamped(fromPixels[index], toPixels[target]);
    }
    if ((double)sum / (double)count >= stopAtOrAbove) return INFINITY;
  }
  return (double)sum / (double)count;
}
