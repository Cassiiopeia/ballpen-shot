import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 내보내기 전 HLG 영상 > SDR 사본 (Android 만, #531)
/// HLG 가 아니거나 기기가 거부하면 원본 그대로 (플러그인의 톤 매핑으로 저장, 내보내기는 실패하지 않음)
class HlgSdrSourceConverter {
  static const MethodChannel _channel = MethodChannel(
    'kr.suhsaechan.ballpen_shot/hlg_sdr',
  );
  static const String _logTag = 'video export';

  /// 합성에 쓸 영상 경로: 변환했으면 outputPath, 아니면 sourcePath (어느 쪽인지 로그)
  Future<String> prepare({
    required String sourcePath,
    required String outputPath,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return sourcePath;
    final Stopwatch stopwatch = Stopwatch()..start();
    try {
      final bool isConverted =
          await _channel.invokeMethod<bool>('convert', <String, String>{
            'sourcePath': sourcePath,
            'outputPath': outputPath,
          }) ??
          false;
      AppLogger.info(
        _logTag,
        'color path : ${isConverted ? 'hlg as sdr' : 'plugin default'}'
        ' convertMs=${stopwatch.elapsedMilliseconds}',
      );
      return isConverted ? outputPath : sourcePath;
    } on PlatformException catch (error) {
      if (error.code == 'cancelled') rethrow;
      AppLogger.warning(
        _logTag,
        'color path : plugin tone map (hlg convert failed)',
        error: error,
      );
      return sourcePath;
    } on MissingPluginException catch (error) {
      AppLogger.warning(
        _logTag,
        'color path : plugin default reason=${FailureReasonClassifier.classify(error).name}',
      );
      return sourcePath;
    }
  }

  Future<void> cancel() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // 채널이 없는 환경 (시험)
    }
  }
}
