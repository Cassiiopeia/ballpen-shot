/// 공유받은 영상을 지금 화면에서 다루는 방법 3개 (#332)
/// open: 홈에서 바로 열기, closeScreensThenOpen: 위 화면을 닫고 열기,
/// addToLibrary: 하던 일을 두고 보관함에만 담기 (저장 안 한 편집, 영상 저장 중, 다른 영상 여는 중)
enum SharedVideoDelivery {
  open,
  closeScreensThenOpen,
  addToLibrary;

  static SharedVideoDelivery resolve({
    required bool isHomeInFront,
    required bool isOpeningVideo,
    required bool hasUnsavedEdit,
    required bool isExportRunning,
  }) {
    if (isOpeningVideo || hasUnsavedEdit || isExportRunning) {
      return SharedVideoDelivery.addToLibrary;
    }
    return isHomeInFront
        ? SharedVideoDelivery.open
        : SharedVideoDelivery.closeScreensThenOpen;
  }
}
