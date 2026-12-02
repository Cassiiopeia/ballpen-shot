/// 캔버스 끌기 동작: 없음, 점 이동, 영상 확대·이동
enum CanvasGestureMode {
  none,
  movePoint,
  transformCanvas;

  /// 끌기 시작 시 동작 결정
  /// 두 손가락 > 확대·이동, 손잡이 위 한 손가락 > 점 이동, 빈 곳 한 손가락 > 확대 상태에서만 영상 이동
  static CanvasGestureMode resolve({
    required int pointerCount,
    required bool hasPressedPoint,
    required bool isZoomed,
  }) {
    if (pointerCount >= 2) return CanvasGestureMode.transformCanvas;
    if (hasPressedPoint) return CanvasGestureMode.movePoint;
    return isZoomed
        ? CanvasGestureMode.transformCanvas
        : CanvasGestureMode.none;
  }
}
