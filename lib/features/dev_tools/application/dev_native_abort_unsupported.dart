/// ffi 가 없는 플랫폼(웹): 네이티브 종료 불가
void abortNativeProcess() =>
    throw UnsupportedError('native abort is not available on this platform');
