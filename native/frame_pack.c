// 프레임 화소 포장 (#675): 회전 전 RGBA > 표시 방향 회색 또는 RGB
// 화소 값·위치는 FramePixelPacker.kt 와 같음 (회색 = (77R+150G+29B)>>8), 메모리 할당 없음 (배열은 전부 Java 소유)
#include <jni.h>
#include <stdint.h>

// 90·270도는 원본을 세로로 훑어 캐시 적중이 낮음: 작은 칸 단위로 돌기
#define BLOCK_SIDE 32

static void pack(const uint8_t *rgba, int32_t sourceWidth, int32_t sourceHeight, int32_t rotation, uint8_t *output,
                 int32_t isGray) {
  const int32_t width = rotation % 180 == 0 ? sourceWidth : sourceHeight;
  const int32_t height = rotation % 180 == 0 ? sourceHeight : sourceWidth;
  // 표시 화면 (0,0) 의 원본 화소 번호, 오른쪽·아래 한 칸마다의 증가량
  int32_t origin = 0, stepColumn = 1, stepRow = sourceWidth;
  if (rotation == 90) {
    origin = (sourceHeight - 1) * sourceWidth;
    stepColumn = -sourceWidth;
    stepRow = 1;
  } else if (rotation == 180) {
    origin = sourceWidth * sourceHeight - 1;
    stepColumn = -1;
    stepRow = -sourceWidth;
  } else if (rotation == 270) {
    origin = sourceWidth - 1;
    stepColumn = sourceWidth;
    stepRow = -1;
  }
  for (int32_t blockTop = 0; blockTop < height; blockTop += BLOCK_SIDE) {
    const int32_t bottom = blockTop + BLOCK_SIDE < height ? blockTop + BLOCK_SIDE : height;
    for (int32_t blockLeft = 0; blockLeft < width; blockLeft += BLOCK_SIDE) {
      const int32_t right = blockLeft + BLOCK_SIDE < width ? blockLeft + BLOCK_SIDE : width;
      for (int32_t y = blockTop; y < bottom; y++) {
        int32_t source = origin + y * stepRow + blockLeft * stepColumn;
        if (isGray) {
          uint8_t *target = output + y * width + blockLeft;
          for (int32_t x = blockLeft; x < right; x++, source += stepColumn) {
            const uint8_t *pixel = rgba + source * 4;
            *target++ = (uint8_t)((77 * pixel[0] + 150 * pixel[1] + 29 * pixel[2]) >> 8);
          }
        } else {
          uint8_t *target = output + (y * width + blockLeft) * 3;
          for (int32_t x = blockLeft; x < right; x++, source += stepColumn) {
            const uint8_t *pixel = rgba + source * 4;
            *target++ = pixel[0];
            *target++ = pixel[1];
            *target++ = pixel[2];
          }
        }
      }
    }
  }
}

// FramePackNative.pack: 배열 길이가 모자라면 false (Kotlin 이 계산)
JNIEXPORT jboolean JNICALL Java_kr_suhsaechan_ballpen_1shot_FramePackNative_pack(
    JNIEnv *env, jobject self, jbyteArray rgba, jint sourceWidth, jint sourceHeight, jint rotation,
    jbyteArray output, jboolean isGray) {
  if (sourceWidth < 0 || sourceHeight < 0) return JNI_FALSE;
  if (rotation != 0 && rotation != 90 && rotation != 180 && rotation != 270) return JNI_FALSE;
  const int64_t pixelCount = (int64_t)sourceWidth * sourceHeight;
  if ((*env)->GetArrayLength(env, rgba) < pixelCount * 4) return JNI_FALSE;
  if ((*env)->GetArrayLength(env, output) < pixelCount * (isGray ? 1 : 3)) return JNI_FALSE;
  uint8_t *input = (*env)->GetPrimitiveArrayCritical(env, rgba, NULL);
  if (input == NULL) return JNI_FALSE;
  uint8_t *target = (*env)->GetPrimitiveArrayCritical(env, output, NULL);
  if (target != NULL) {
    pack(input, sourceWidth, sourceHeight, rotation, target, isGray ? 1 : 0);
    (*env)->ReleasePrimitiveArrayCritical(env, output, target, 0);
  }
  (*env)->ReleasePrimitiveArrayCritical(env, rgba, input, JNI_ABORT);
  return target != NULL ? JNI_TRUE : JNI_FALSE;
}
