// 네이티브 빈 메모리 반납 (#471): dart:ffi 가 있는 플랫폼만, 그 외(웹)는 아무것도 하지 않음
export 'native_heap_trim_stub.dart'
    if (dart.library.ffi) 'native_heap_trim_native.dart';
