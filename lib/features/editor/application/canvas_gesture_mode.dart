/// 캔버스 끌기 동작: 없음, 점 이동, 영상 확대·이동, 프레임 넘기기
enum CanvasGestureMode {
  none,
  movePoint,
  transformCanvas,
  scrubFrames;

  /// 끌기 시작 시 동작 결정
  /// 두 손가락 > 확대·이동, 손잡이 위 한 손가락 > 점 이동, 빈 곳 한 손가락 > 확대 상태면 영상 이동, 아니면 프레임 넘기기
  /// 두 손가락이 닿았던 조작에서 남은 한 손가락은 프레임을 넘기지 않음
  static CanvasGestureMode resolve({
    required int pointerCount,
    required bool hasPressedPoint,
    required bool isZoomed,
    bool hasUsedMultiplePointers = false,
  }) {
    if (pointerCount >= 2) return CanvasGestureMode.transformCanvas;
    if (hasPressedPoint) return CanvasGestureMode.movePoint;
    if (isZoomed) return CanvasGestureMode.transformCanvas;
    return hasUsedMultiplePointers
        ? CanvasGestureMode.none
        : CanvasGestureMode.scrubFrames;
  }
}
