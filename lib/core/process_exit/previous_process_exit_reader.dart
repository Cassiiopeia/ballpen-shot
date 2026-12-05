import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';

/// 직전 프로세스 종료 정보 읽기 (예외 없음, 못 읽으면 unknown)
abstract interface class PreviousProcessExitReader {
  Future<PreviousProcessExit> read();
}

/// 채널로 읽기: Android ApplicationExitInfo(11 미만 unknown), iOS 앱 버전 바뀜만 packageUpdated (#224), 실패는 unknown
/// 채널 이름·메서드는 android ProcessExitChannel.kt, ios ProcessExitChannel.swift 와 같아야 함
class PlatformPreviousProcessExitReader implements PreviousProcessExitReader {
  const PlatformPreviousProcessExitReader();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.processExit,
  );
  static const String _readMethodName = 'readPreviousProcessExit';
  // 채널 응답 대기 상한 (앱 시작을 막지 않음)
  static const Duration _readTimeout = Duration(seconds: 3);

  @override
  Future<PreviousProcessExit> read() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return PreviousProcessExit.unknown;
    }
    try {
      return PreviousProcessExit.fromChannelMap(
        await _channel
            .invokeMapMethod<Object?, Object?>(_readMethodName)
            .timeout(_readTimeout),
      );
    } catch (error) {
      AppLogger.warning(
        'process exit',
        'read failed : ${FailureReasonClassifier.classify(error).name}',
      );
      return PreviousProcessExit.unknown;
    }
  }
}

final previousProcessExitReaderProvider = Provider<PreviousProcessExitReader>(
  (Ref ref) => const PlatformPreviousProcessExitReader(),
);

/// 직전 프로세스 종료 정보: 앱 실행당 한 번 읽고 로그에 남김 (재시도 판정·피드백이 같은 값을 씀)
final previousProcessExitProvider = FutureProvider<PreviousProcessExit>((
  Ref ref,
) async {
  final PreviousProcessExit exit = await ref
      .read(previousProcessExitReaderProvider)
      .read();
  AppLogger.info(
    'process exit',
    'previous : reason=${exit.reason.name} code=${exit.rawReasonCode}'
        ' at=${exit.exitedAt?.toIso8601String()} description=${exit.description}',
  );
  return exit;
});
