import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 가져올 때 HDR(HLG·PQ) 영상 > 표준 톤 매핑한 SDR 사본 계약
abstract class ShotVideoColorConverter {
  /// HDR 라서 outputPath 에 SDR 사본을 만들었으면 true, HDR 가 아니거나 만들지 못했으면 false (오류는 던지지 않음)
  Future<bool> convertToSdr({
    required String sourcePath,
    required String outputPath,
  });
}

/// 기기 기본 기능으로 변환 (Android 만, 내보내기 변환과 같은 네이티브 채널)
class NativeShotVideoColorConverter implements ShotVideoColorConverter {
  const NativeShotVideoColorConverter();

  static const MethodChannel _channel = MethodChannel(
    'kr.suhsaechan.ballpen_shot/hlg_sdr',
  );

  @override
  Future<bool> convertToSdr({
    required String sourcePath,
    required String outputPath,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    final Stopwatch stopwatch = Stopwatch()..start();
    try {
      final bool isConverted =
          await _channel.invokeMethod<bool>('convertToSdr', <String, String>{
            'sourcePath': sourcePath,
            'outputPath': outputPath,
          }) ??
          false;
      AppLogger.info(
        'shot library video color',
        'import : ${isConverted ? 'hdr > sdr' : 'kept'} convertMs=${stopwatch.elapsedMilliseconds}',
      );
      return isConverted;
    } on PlatformException catch (error) {
      AppLogger.warning(
        'shot library video color',
        'convert failed : keep original',
        error: error,
      );
      return false;
    } on MissingPluginException catch (error) {
      AppLogger.warning(
        'shot library video color',
        'convert unavailable : reason=${FailureReasonClassifier.classify(error).name}',
      );
      return false;
    }
  }
}
