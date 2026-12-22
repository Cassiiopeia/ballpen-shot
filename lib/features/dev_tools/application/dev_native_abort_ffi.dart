import 'dart:ffi' as ffi;

/// 네이티브 abort 호출 (ffi 지원 플랫폼)
void abortNativeProcess() => ffi.DynamicLibrary.process()
    .lookupFunction<ffi.Void Function(), void Function()>('abort')();
