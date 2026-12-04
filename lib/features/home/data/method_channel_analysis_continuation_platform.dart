import 'dart:async';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';

/// 네이티브 채널 기반 앱 밖 이어 가기 (#152)
/// Android AnalysisContinuationService(포그라운드 서비스), iOS AnalysisContinuationChannel.swift
/// 메서드·인자 이름은 두 네이티브 파일과 같아야 함
class MethodChannelAnalysisContinuationPlatform
    implements AnalysisContinuationPlatform {
  MethodChannelAnalysisContinuationPlatform() {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  static const String _logTag = 'analysis continuation';
  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.analysisContinuation,
  );

  final StreamController<AnalysisContinuationEvent> _eventController =
      StreamController<AnalysisContinuationEvent>.broadcast();

  @override
  Stream<AnalysisContinuationEvent> get events => _eventController.stream;

  @override
  Future<AnalysisContinuationMode> start(
    AnalysisContinuationProgress progress,
  ) async {
    final String? modeName = await _invoke<String>(
      'startContinuation',
      _toArguments(progress),
    );
    return AnalysisContinuationMode.values
            .where((AnalysisContinuationMode mode) => mode.name == modeName)
            .firstOrNull ??
        AnalysisContinuationMode.unavailable;
  }

  @override
  Future<void> update(AnalysisContinuationProgress progress) =>
      _invoke<void>('updateContinuation', _toArguments(progress));

  @override
  Future<void> stop() => _invoke<void>('stopContinuation');

  @override
  Future<void> showCompletion({required String title, String? detail}) =>
      _invoke<void>('showCompletionNotification', <String, Object?>{
        'title': title,
        'detail': detail,
      });

  /// 진행 > 채널 인자 (문구는 Dart 원본, 진행률은 0..100)
  Map<String, Object?> _toArguments(AnalysisContinuationProgress progress) =>
      <String, Object?>{
        'title': AnalysisContinuationTexts.toProgressTitle(progress),
        'detail': AnalysisContinuationTexts.toProgressDetail(progress),
        'percent': progress.percent,
        'cancelLabel': AnalysisContinuationTexts.cancelAction,
      };

  /// 네이티브 > Dart 사건 (모르는 메서드는 무시)
  Future<void> _onNativeCall(MethodCall call) async {
    final AnalysisContinuationEvent? event = AnalysisContinuationEvent.values
        .where((AnalysisContinuationEvent value) => value.name == call.method)
        .firstOrNull;
    AppLogger.info(_logTag, 'native event : ${call.method}');
    if (event != null) _eventController.add(event);
  }

  /// 채널 호출 (실패하면 기록만 하고 null > 앱 안에서만 진행)
  Future<T?> _invoke<T>(String methodName, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(methodName, arguments);
    } on Exception catch (error) {
      AppLogger.error(_logTag, '$methodName failed', error: error);
      return null;
    }
  }
}
