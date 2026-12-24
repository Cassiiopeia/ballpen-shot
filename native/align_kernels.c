// 화면 정렬 핫루프: 프레임 변환·이동량 비교 (#509), 축소·반 축소·소수점 보정 (#675), 모델 입력 채우기·상자 정렬·광류 추적 (#734)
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

// 비행 상자 정렬 (#734, model_input_builder.dart warpBox·_Sampler 와 같은 식·순서): 1/32 단위 좌표, 정수 가중치(합 1024), 영상 밖 이웃은 0
// 좌표가 수가 아니거나 너무 크면 1 (Dart 는 그 좌표에서 예외를 내므로 호출부가 Dart 로 다시 계산), 성공 0
#define SAMPLE_LIMIT 1.0e15
int32_t bs_warp_box(const uint8_t *rgb, int32_t sourceWidth, int32_t sourceHeight, double planeLeft, double planeTop,
                    const double *m, int32_t boxLeft, int32_t boxTop, int32_t width, int32_t height, uint8_t *warped) {
  const double m0 = m[0], m1 = m[1], m2 = m[2], m3 = m[3], m4 = m[4], m5 = m[5], m6 = m[6], m7 = m[7], m8 = m[8];
  for (int32_t row = 0; row < height; row++) {
    const double y = (double)(boxTop + row);
    const double m1y = m1 * y, m4y = m4 * y, m7y = m7 * y;
    for (int32_t column = 0; column < width; column++) {
      const double x = (double)(boxLeft + column);
      const double w = m6 * x + m7y + m8;
      const double frameX = (m0 * x + m1y + m2) / w;
      const double frameY = (m3 * x + m4y + m5) / w;
      const double scaledU = (frameX - planeLeft) * 32.0;
      const double scaledV = (frameY - planeTop) * 32.0;
      if (!(fabs(scaledU) < SAMPLE_LIMIT && fabs(scaledV) < SAMPLE_LIMIT)) return 1;
      const int64_t scaledX = llround(scaledU), scaledY = llround(scaledV);
      const int64_t sampleColumn = scaledX >> 5, sampleRow = scaledY >> 5;
      const int32_t fractionX = (int32_t)(scaledX & 31), fractionY = (int32_t)(scaledY & 31);
      const int32_t restX = 32 - fractionX, restY = 32 - fractionY;
      const int32_t topLeftWeight = restX * restY, topRightWeight = fractionX * restY;
      const int32_t bottomLeftWeight = restX * fractionY, bottomRightWeight = fractionX * fractionY;
      uint8_t *target = warped + ((int64_t)row * width + column) * 3;
      const int isInside = sampleColumn >= 0 && sampleRow >= 0 && sampleColumn + 1 < sourceWidth && sampleRow + 1 < sourceHeight;
      for (int channel = 0; channel < 3; channel++) {
        int32_t sum;
        if (isInside) {
          const uint8_t *topLeft = rgb + (sampleRow * sourceWidth + sampleColumn) * 3 + channel;
          const uint8_t *bottomLeft = topLeft + (int64_t)sourceWidth * 3;
          sum = topLeft[0] * topLeftWeight + topLeft[3] * topRightWeight + bottomLeft[0] * bottomLeftWeight +
                bottomLeft[3] * bottomRightWeight;
        } else {
          sum = 0;
          for (int corner = 0; corner < 4; corner++) {
            const int64_t cornerColumn = sampleColumn + (corner & 1), cornerRow = sampleRow + (corner >> 1);
            if (cornerColumn < 0 || cornerRow < 0 || cornerColumn >= sourceWidth || cornerRow >= sourceHeight) continue;
            const int32_t weight = corner == 0 ? topLeftWeight : corner == 1 ? topRightWeight
                                  : corner == 2 ? bottomLeftWeight : bottomRightWeight;
            sum += rgb[(cornerRow * sourceWidth + cornerColumn) * 3 + channel] * weight;
          }
        }
        const int32_t value = (sum + 512) >> 10;
        target[channel] = (uint8_t)(value > 255 ? 255 : value);
      }
    }
  }
  return 0;
}

// 광류 루카스-카나데 한 층 (#734, pyramid_lucas_kanade.dart·optical_flow_pyramid.dart 와 같은 식·순서)
// Dart 는 double 로 계산해 float 창에 담으므로 곱·뺄셈 전에 double 로 올림
#define LK_SIDE 15
#define LK_AREA (LK_SIDE * LK_SIDE)
#define LK_HALF_LIMIT 1.0e9

static inline int32_t reflected(int32_t position, int32_t size) {
  if (size == 1) return 0;
  while (position < 0 || position >= size) position = position < 0 ? -position : 2 * size - position - 2;
  return position;
}

static void fill_window(const float *plane, int32_t width, int32_t height, double x, double y, float *window, int isReflected) {
  const int32_t left = (int32_t)floor(x), top = (int32_t)floor(y);
  const double partX = x - left, partY = y - top;
  const double topLeft = (1 - partX) * (1 - partY);
  const double topRight = partX * (1 - partY);
  const double bottomLeft = (1 - partX) * partY;
  const double bottomRight = partX * partY;
  const int isInside = left >= 0 && top >= 0 && left + LK_SIDE < width && top + LK_SIDE < height;
  for (int32_t row = 0; row < LK_SIDE; row++) {
    for (int32_t column = 0; column < LK_SIDE; column++) {
      const int32_t sourceColumn = left + column, sourceRow = top + row;
      double value;
      if (isInside) {
        const float *at = plane + (int64_t)sourceRow * width + sourceColumn;
        value = at[0] * topLeft + at[1] * topRight + at[width] * bottomLeft + at[width + 1] * bottomRight;
      } else {
        double corner[4];
        for (int index = 0; index < 4; index++) {
          int32_t cornerColumn = sourceColumn + (index & 1), cornerRow = sourceRow + (index >> 1);
          if (cornerColumn < 0 || cornerRow < 0 || cornerColumn >= width || cornerRow >= height) {
            if (!isReflected) {
              corner[index] = 0;
              continue;
            }
            cornerColumn = reflected(cornerColumn, width);
            cornerRow = reflected(cornerRow, height);
          }
          corner[index] = plane[(int64_t)cornerRow * width + cornerColumn];
        }
        value = corner[0] * topLeft + corner[1] * topRight + corner[2] * bottomLeft + corner[3] * bottomRight;
      }
      window[row * LK_SIDE + column] = (float)value;
    }
  }
}

static int is_window_outside(int32_t width, int32_t height, double x, double y) {
  const double left = floor(x), top = floor(y);
  return left < -LK_SIDE || left >= width || top < -LK_SIDE || top >= height;
}

// next: 점마다 x, y (입력 = 시작값, 출력 = 보정값), tracked: 점마다 성공 1
// 좌표가 수가 아니거나 너무 크면 1 (Dart 는 그 좌표에서 예외를 내므로 호출부가 Dart 로 다시 계산), 성공 0
int32_t bs_lk_level(const float *fromPixels, const float *gradientX, const float *gradientY, int32_t fromWidth,
                    int32_t fromHeight, const float *toPixels, int32_t toWidth, int32_t toHeight, const double *start,
                    double *next, uint8_t *tracked, int32_t count) {
  float window[LK_AREA], windowX[LK_AREA], windowY[LK_AREA], moved[LK_AREA];
  const double minimumEigenvaluePerPixel = 0.1024, minimumDeterminant = 1.1920929e-7 * 1024 * 1024;
  for (int32_t point = 0; point < count; point++) {
    const double startX = start[point * 2], startY = start[point * 2 + 1];
    double nextX = next[point * 2], nextY = next[point * 2 + 1];
    tracked[point] = 0;
    if (!(fabs(startX) < LK_HALF_LIMIT && fabs(startY) < LK_HALF_LIMIT && fabs(nextX) < LK_HALF_LIMIT &&
          fabs(nextY) < LK_HALF_LIMIT))
      return 1;
    if (is_window_outside(fromWidth, fromHeight, startX, startY)) continue;
    fill_window(fromPixels, fromWidth, fromHeight, startX, startY, window, 1);
    fill_window(gradientX, fromWidth, fromHeight, startX, startY, windowX, 0);
    fill_window(gradientY, fromWidth, fromHeight, startX, startY, windowY, 0);
    double a11 = 0, a12 = 0, a22 = 0;
    for (int index = 0; index < LK_AREA; index++) {
      a11 += (double)windowX[index] * (double)windowX[index];
      a12 += (double)windowX[index] * (double)windowY[index];
      a22 += (double)windowY[index] * (double)windowY[index];
    }
    const double determinant = a11 * a22 - a12 * a12;
    const double minimumEigenvalue = (a22 + a11 - sqrt((a11 - a22) * (a11 - a22) + 4 * a12 * a12)) / (2 * LK_AREA);
    if (minimumEigenvalue < minimumEigenvaluePerPixel || determinant < minimumDeterminant) continue;
    double previousStepX = 0, previousStepY = 0;
    int isLost = 0;
    for (int iteration = 0; iteration < 30; iteration++) {
      if (!(fabs(nextX) < LK_HALF_LIMIT && fabs(nextY) < LK_HALF_LIMIT)) return 1;
      if (is_window_outside(toWidth, toHeight, nextX, nextY)) {
        isLost = 1;
        break;
      }
      fill_window(toPixels, toWidth, toHeight, nextX, nextY, moved, 1);
      double b1 = 0, b2 = 0;
      for (int index = 0; index < LK_AREA; index++) {
        const double difference = (double)moved[index] - (double)window[index];
        b1 += difference * windowX[index];
        b2 += difference * windowY[index];
      }
      const double stepX = (a12 * b2 - a22 * b1) / determinant;
      const double stepY = (a12 * b1 - a11 * b2) / determinant;
      nextX += stepX;
      nextY += stepY;
      if (stepX * stepX + stepY * stepY <= 0.0001) break;
      if (iteration > 0 && fabs(stepX + previousStepX) < 0.01 && fabs(stepY + previousStepY) < 0.01) {
        nextX -= stepX * 0.5;
        nextY -= stepY * 0.5;
        break;
      }
      previousStepX = stepX;
      previousStepY = stepY;
    }
    next[point * 2] = nextX;
    next[point * 2 + 1] = nextY;
    tracked[point] = isLost ? 0 : 1;
  }
  return 0;
}
