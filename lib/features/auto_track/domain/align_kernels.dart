// 화면 정렬 C 코드 (#509): dart:ffi 가 있는 플랫폼만, 그 외(웹)는 Dart 계산
export 'align_kernels_stub.dart'
    if (dart.library.ffi) 'align_kernels_native.dart';
