import 'dart:async';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/ios_exit_diagnostics_reader.dart';

/// 종료 정보 채널의 iOS 진단 메서드 호출 (ios ProcessExitChannel.swift 와 같은 메서드 이름)
class PlatformIosExitDiagnosticsReader implements IosExitDiagnosticsReader {
  const PlatformIosExitDiagnosticsReader();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.processExit,
  );
  static const String _startMethodName = 'startExitDiagnostics';
  static const String _readMethodName = 'readExitDiagnostics';
  // 채널 응답 대기 상한 (앱 시작·피드백 보내기를 막지 않음)
  static const Duration _callTimeout = Duration(seconds: 3);
  static const String _logTag = 'process exit';

  @override
  Future<void> start() async {
    try {
      await _channel.invokeMethod<void>(_startMethodName).timeout(_callTimeout);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'ios diagnostics start failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  @override
  Future<Map<Object?, Object?>?> read() async {
    try {
      return await _channel
          .invokeMapMethod<Object?, Object?>(_readMethodName)
          .timeout(_callTimeout);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'ios diagnostics read failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return null;
    }
  }
}
