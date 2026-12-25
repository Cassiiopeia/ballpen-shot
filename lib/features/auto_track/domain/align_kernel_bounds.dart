/// C 커널 호출 전 버퍼 범위 확인: C 는 범위를 벗어나도 예외 없이 읽거나 앱이 종료
/// false > Dart 계산 (잘못된 크기는 Dart 가 예외로 알림)
abstract final class AlignKernelBounds {
  /// 버퍼가 가로x세로 화소를 담는지
  static bool holds(List<num> buffer, int width, int height) =>
      width >= 0 && height >= 0 && buffer.length >= width * height;

  /// 모델 입력 채우기·상자 정렬: RGB 3바이트 화소가 모두 버퍼 안, 상자 크기가 음수가 아님
  static bool canReadRgb({
    required List<int> rgb,
    required int sourceWidth,
    required int sourceHeight,
    required int width,
    required int height,
  }) =>
      width >= 0 &&
      height >= 0 &&
      sourceWidth >= 0 &&
      sourceHeight >= 0 &&
      rgb.length >= sourceWidth * sourceHeight * 3;

  /// 정사각 평균 축소: 배율 1 이상, 읽는 칸이 원본 안
  static bool canShrink({
    required List<int> source,
    required int sourceWidth,
    required int width,
    required int height,
    required int factor,
  }) =>
      factor >= 1 &&
      width * factor <= sourceWidth &&
      holds(source, sourceWidth, height * factor);

  /// 겹침 비교: 간격 1 이상, 두 장의 비교 영역과 이동한 영역이 모두 화면 안 (빈 영역은 읽지 않음)
  static bool canCompare({
    required int fromLength,
    required int toLength,
    required int width,
    required ({int left, int right, int top, int bottom}) span,
    required int shiftX,
    required int shiftY,
    required int stride,
  }) {
    if (stride < 1) return false;
    if (span.right <= span.left || span.bottom <= span.top) return true;
    return span.left >= 0 &&
        span.top >= 0 &&
        span.right <= width &&
        span.left + shiftX >= 0 &&
        span.top + shiftY >= 0 &&
        span.right + shiftX <= width &&
        span.bottom * width <= fromLength &&
        (span.bottom + shiftY) * width <= toLength;
  }
}
