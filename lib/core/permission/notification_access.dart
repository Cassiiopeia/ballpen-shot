import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';

/// 알림 권한 (분석 완료·진행 알림, #152): 상태 읽기(묻지 않음), 요청(처음이면 OS 요청 창)
abstract interface class NotificationAccess {
  Future<AppPermissionStatus> readStatus();

  /// 이미 허용이면 창 없이 granted, 이미 거절했으면 OS가 창 없이 denied
  Future<AppPermissionStatus> request();
}

/// 네이티브 채널 기반 알림 권한: iOS UNUserNotificationCenter, Android 13 이상 POST_NOTIFICATIONS
/// Android는 아직 묻지 않음과 거절을 OS가 구분해 주지 않아 요청 기록으로 나눔
/// 메서드 이름은 android AnalysisContinuationChannel.kt, ios AnalysisContinuationChannel.swift 와 같아야 함
class PlatformNotificationAccess implements NotificationAccess {
  PlatformNotificationAccess({required AppPreferenceStore preferenceStore})
    : _preferenceStore = preferenceStore;

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.analysisContinuation,
  );
  static const String _readStatusMethodName = 'readNotificationStatus';
  static const String _requestMethodName = 'requestNotificationPermission';
  // 네이티브 상태 값 3개: granted 허용, denied 거절, notDetermined 아직 모름(요청 기록으로 판단)
  static const String _grantedValue = 'granted';
  static const String _deniedValue = 'denied';

  // preferences.json: 알림 권한을 한 번이라도 요청했는지 (true 요청함)
  static const String hasRequestedPreferenceKey =
      'hasRequestedNotificationAccess';

  final AppPreferenceStore _preferenceStore;

  @override
  Future<AppPermissionStatus> readStatus() async {
    final String? nativeStatus = await _invoke(_readStatusMethodName);
    if (nativeStatus == _grantedValue) return AppPermissionStatus.granted;
    if (nativeStatus == _deniedValue) return AppPermissionStatus.denied;
    final bool hasRequested =
        await _preferenceStore.readBool(hasRequestedPreferenceKey) ?? false;
    return hasRequested
        ? AppPermissionStatus.denied
        : AppPermissionStatus.notRequested;
  }

  @override
  Future<AppPermissionStatus> request() async {
    final String? nativeStatus = await _invoke(_requestMethodName);
    await _preferenceStore.writeBool(
      hasRequestedPreferenceKey,
      isEnabled: true,
    );
    AppLogger.info('notification access', 'requested : result=$nativeStatus');
    return nativeStatus == _grantedValue
        ? AppPermissionStatus.granted
        : AppPermissionStatus.denied;
  }

  /// 채널 호출 (실패하면 null > 상태를 모름으로 처리)
  Future<String?> _invoke(String methodName) async {
    try {
      return await _channel.invokeMethod<String>(methodName);
    } on Exception catch (error) {
      AppLogger.error(
        'notification access',
        '$methodName failed',
        error: error,
      );
      return null;
    }
  }
}
