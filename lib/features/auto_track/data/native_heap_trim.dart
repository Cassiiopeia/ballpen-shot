import 'dart:ffi';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';

typedef _MalloptNative = Int32 Function(Int32 option, Int32 argument);
typedef _Mallopt = int Function(int option, int argument);

/// 해제한 네이티브 메모리를 시스템에 반납: 모델 세션·디코더를 닫아도 할당기가 빈 페이지를 쥐고 있음
/// Android 만 (bionic mallopt, API 26+), 그 외와 실패는 아무것도 하지 않음, 분석 결과와 무관
abstract final class NativeHeapTrim {
  // bionic <malloc.h> M_PURGE: 빈 페이지 즉시 반납 (모르는 기기는 0 반환)
  static const int _purgeOption = -101;
  static const String _logTag = 'memory pause';

  static void run() {
    if (!Platform.isAndroid) return;
    final Stopwatch clock = Stopwatch()..start();
    try {
      final int purgeResult = DynamicLibrary.process()
          .lookupFunction<_MalloptNative, _Mallopt>('mallopt')(_purgeOption, 0);
      AppLogger.info(
        _logTag,
        'native heap trimmed : result=$purgeResult ms=${clock.elapsedMilliseconds}',
      );
    } on ArgumentError catch (error) {
      // mallopt 가 없는 기기
      AppLogger.warning(_logTag, 'native heap trim unavailable', error: error);
    }
  }
}
