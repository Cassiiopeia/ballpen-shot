import 'dart:async';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

import '../domain/device_memory_budget.dart';

/// 기기 메모리 예산 채널 (#223): readMemoryBudget(앱 > 네이티브), onMemoryWarning(네이티브 > 앱)
/// 채널 이름·메서드·키는 android MemoryBudgetChannel.kt, ios MemoryBudgetChannel.swift 와 같아야 함
class PlatformMemoryBudgetReader implements MemoryBudgetReader {
  PlatformMemoryBudgetReader();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.memoryBudget,
  );
  static const String _readMethodName = 'readMemoryBudget';
  static const String _memoryWarningMethodName = 'onMemoryWarning';
  // 응답 대기 상한 (분석 시작을 막지 않음, 넘으면 예산 모름)
  static const Duration _readTimeout = Duration(seconds: 2);
  static const String _logTag = 'memory budget';

  @override
  Future<DeviceMemoryBudget?> readMemoryBudget() async {
    try {
      return DeviceMemoryBudget.fromPlatformReply(
        await _channel
            .invokeMapMethod<Object?, Object?>(_readMethodName)
            .timeout(_readTimeout),
      );
    } on MissingPluginException {
      // 채널이 없는 플랫폼(웹·시험)은 예산 모름
      return null;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'read failed : ${FailureReasonClassifier.classify(error).name}',
      );
      return null;
    }
  }

  /// 네이티브가 보내는 경고 > onMemoryWarning(source) (source 없으면 unknown)
  @override
  void listenMemoryWarnings(void Function(String source) onMemoryWarning) {
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method != _memoryWarningMethodName) return;
      final Object? source = call.arguments;
      onMemoryWarning(source is String ? source : 'unknown');
    });
  }
}
