import 'dart:async';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/core/l10n/device_localizations.dart';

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

  // 채널 실패로 방식을 못 받았을 때 사유
  static const String _channelFailedReason = 'channelFailed';

  final StreamController<AnalysisContinuationNativeEvent> _eventController =
      StreamController<AnalysisContinuationNativeEvent>.broadcast();

  @override
  Stream<AnalysisContinuationNativeEvent> get events => _eventController.stream;

  /// 시작 응답: Android 는 {mode, reason}, iOS 는 방식 이름만 (모르는 모양·채널 실패는 unavailable)
  @override
  Future<AnalysisContinuationStartResult> start(
    AnalysisContinuationProgress progress,
  ) async {
    final Object? response = await _invoke<Object>(
      'startContinuation',
      _toArguments(progress),
    );
    if (response == null) {
      return (
        mode: AnalysisContinuationMode.unavailable,
        unavailableReason: _channelFailedReason,
      );
    }
    final Object? modeName = response is Map ? response['mode'] : response;
    final Object? reason = response is Map ? response['reason'] : null;
    return (
      mode:
          AnalysisContinuationMode.values
              .where((AnalysisContinuationMode mode) => mode.name == modeName)
              .firstOrNull ??
          AnalysisContinuationMode.unavailable,
      unavailableReason: reason is String ? reason : null,
    );
  }

  @override
  Future<void> update(AnalysisContinuationProgress progress) =>
      _invoke<void>('updateContinuation', _toArguments(progress));

  @override
  Future<void> stop() => _invoke<void>('stopContinuation');

  @override
  Future<void> showNotification({required String title, String? detail}) =>
      _invoke<void>('showCompletionNotification', <String, Object?>{
        'title': title,
        'detail': detail,
      });

  /// 진행 > 채널 인자 (문구는 Dart 원본, 진행률은 0..100)
  Map<String, Object?> _toArguments(AnalysisContinuationProgress progress) {
    final AppLocalizations texts = lookupDeviceLocalizations();
    return <String, Object?>{
      'title': AnalysisContinuationTexts.toProgressTitle(texts, progress),
      'detail': AnalysisContinuationTexts.toProgressDetail(texts, progress),
      'percent': progress.percent,
      // iOS: 시스템이 작업을 끝낼 때 보여 줄 문구
      'pausedTitle': AnalysisContinuationTexts.toPausedTitle(texts, progress),
      'pausedDetail': AnalysisContinuationTexts.toResumeOnOpenDetail(texts),
      'cancelLabel': AnalysisContinuationTexts.toCancelAction(texts),
    };
  }

  /// 네이티브 > Dart 사건 + 사유 인자 (모르는 메서드는 무시)
  Future<void> _onNativeCall(MethodCall call) async {
    final AnalysisContinuationEvent? event = AnalysisContinuationEvent.values
        .where((AnalysisContinuationEvent value) => value.name == call.method)
        .firstOrNull;
    final Object? reason = call.arguments;
    AppLogger.info(_logTag, 'native event : ${call.method} reason=$reason');
    if (event != null) {
      _eventController.add((
        type: event,
        reason: reason is String ? reason : null,
      ));
    }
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
