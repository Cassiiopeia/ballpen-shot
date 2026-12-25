// 화면 정렬 핫루프: 프레임 변환·이동량 비교 (#509), 축소·반 축소·소수점 보정 (#675), 모델 입력 채우기 (#734)
// 식·연산 순서는 frame_warper.dart·plane_shift_estimator.dart·subpixel_shift_refiner.dart 와 같음
// -ffp-contract=off 로 결과 비트 동일 (hook/build.dart), 메모리 할당 없음 (버퍼는 전부 Dart 소유)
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

// 정사각 평균 축소 (FrameWarper.shrink)
void bs_shrink(const uint8_t *from, int32_t sourceWidth, int32_t width, int32_t height, int32_t factor, uint8_t *pixels) {
  const int32_t area = factor * factor, half = area / 2;
  for (int32_t row = 0; row < height; row++) {
    for (int32_t column = 0; column < width; column++) {
      int32_t sum = 0;
      for (int32_t dy = 0; dy < factor; dy++) {
        const int32_t start = (row * factor + dy) * sourceWidth;
        for (int32_t dx = 0; dx < factor; dx++) sum += from[start + column * factor + dx];
      }
      pixels[row * width + column] = (uint8_t)((sum + half) / area);
    }
  }
}

// 피라미드 한 단계: 2x2 평균, 제외 표시는 OR (반환: 전체 제외 표시 OR)
int32_t bs_halve(const uint8_t *finerPixels, const uint8_t *finerMask, int32_t finerWidth, int32_t width,
                 int32_t height, uint8_t *pixels, uint8_t *mask) {
  int32_t excludedFlags = 0;
  for (int32_t row = 0; row < height; row++) {
    for (int32_t column = 0; column < width; column++) {
      const int32_t source = row * 2 * finerWidth + column * 2;
      const int32_t below = source + finerWidth;
      pixels[row * width + column] = (uint8_t)((finerPixels[source] + finerPixels[source + 1] + finerPixels[below] +
                                                finerPixels[below + 1] + 2) >> 2);
      const int32_t flag = finerMask[source] | finerMask[source + 1] | finerMask[below] | finerMask[below + 1];
      mask[row * width + column] = (uint8_t)flag;
      excludedFlags |= flag;
    }
  }
  return excludedFlags;
}

// SubpixelShiftRefiner 와 같은 값
#define REFINE_ITERATIONS 4
#define REFINE_MAX_DIFFERENCE 30.0
#define REFINE_MAX_CORRECTION 1.0

static inline double within(double value, double lower, double upper) {
  return value < lower ? lower : (value > upper ? upper : value);
}

// 소수점 이동량 보정, 결과 shift[0]=x, shift[1]=y
void bs_refine(const uint8_t *from, const uint8_t *to, const uint8_t *fromMask, const uint8_t *toMask, int32_t width,
               int32_t height, int32_t shiftX, int32_t shiftY, int32_t stride, double *shift) {
  double x = shiftX, y = shiftY;
  for (int32_t iteration = 0; iteration < REFINE_ITERATIONS; iteration++) {
    const int32_t wholeX = (int32_t)floor(x), wholeY = (int32_t)floor(y);
    const double partX = x - wholeX, partY = y - wholeY;
    const double topLeft = (1 - partX) * (1 - partY);
    const double topRight = partX * (1 - partY);
    const double bottomLeft = (1 - partX) * partY;
    const double bottomRight = partX * partY;
    double xx = 0, xy = 0, yy = 0, xe = 0, ye = 0;
    for (int32_t row = 1; row < height - 1; row += stride) {
      const int32_t targetRow = row + wholeY;
      if (targetRow < 0 || targetRow >= height - 1) continue;
      for (int32_t column = 1; column < width - 1; column += stride) {
        const int32_t targetColumn = column + wholeX;
        if (targetColumn < 0 || targetColumn >= width - 1) continue;
        const int32_t index = row * width + column;
        const int32_t target = targetRow * width + targetColumn;
        if (fromMask[index] != 0 || toMask[target] != 0) continue;
        const double difference = to[target] * topLeft + to[target + 1] * topRight + to[target + width] * bottomLeft +
                                  to[target + width + 1] * bottomRight - from[index];
        if (fabs(difference) > REFINE_MAX_DIFFERENCE) continue;
        const double slopeX = (from[index + 1] - from[index - 1]) / 2.0;
        const double slopeY = (from[index + width] - from[index - width]) / 2.0;
        xx += slopeX * slopeX;
        xy += slopeX * slopeY;
        yy += slopeY * slopeY;
        xe += slopeX * difference;
        ye += slopeY * difference;
      }
    }
    const double determinant = xx * yy - xy * xy;
    if (determinant <= 0) break;
    x = within(x - (yy * xe - xy * ye) / determinant, shiftX - REFINE_MAX_CORRECTION, shiftX + REFINE_MAX_CORRECTION);
    y = within(y - (xx * ye - xy * xe) / determinant, shiftY - REFINE_MAX_CORRECTION, shiftY + REFINE_MAX_CORRECTION);
  }
  shift[0] = x;
  shift[1] = y;
}

// 모델 입력 한 장 (#734, model_input_builder.dart stackCrop 과 같은 값): 상자 안 RGB / 255 를 채널 평면 3개로, 영상 밖은 쓰지 않음
void bs_stack_plane(const uint8_t *rgb, int32_t sourceWidth, int32_t sourceHeight, int32_t left, int32_t top,
                    int32_t width, int32_t height, float *stacked) {
  float scaled[256];
  for (int32_t value = 0; value < 256; value++) scaled[value] = (float)(value / 255.0);
  const int32_t firstRow = top < 0 ? -top : 0;
  const int32_t endRow = sourceHeight - top < height ? sourceHeight - top : height;
  const int32_t firstColumn = left < 0 ? -left : 0;
  const int32_t endColumn = sourceWidth - left < width ? sourceWidth - left : width;
  const int64_t planeSize = (int64_t)width * height;
  for (int32_t row = firstRow; row < endRow; row++) {
    const uint8_t *from = rgb + ((int64_t)(top + row) * sourceWidth + left + firstColumn) * 3;
    float *red = stacked + (int64_t)row * width;
    float *green = red + planeSize, *blue = green + planeSize;
    for (int32_t column = firstColumn; column < endColumn; column++, from += 3) {
      red[column] = scaled[from[0]];
      green[column] = scaled[from[1]];
      blue[column] = scaled[from[2]];
    }
  }
}
