/// 웹 등 dart:ffi 가 없는 플랫폼: 반납할 네이티브 메모리 없음
abstract final class NativeHeapTrim {
  static void run() {}
}
