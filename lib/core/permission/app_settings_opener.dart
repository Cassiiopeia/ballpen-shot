import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 이 앱의 시스템 설정 화면 열기 (권한을 다시 켜는 곳)
abstract interface class AppSettingsOpener {
  /// 열지 못하면 기록만 함 (누른 화면은 그대로)
  Future<void> open();
}

/// 네이티브 채널로 설정 열기: iOS openSettingsURLString, Android 앱 정보 화면
/// 채널 이름·메서드는 ios/Runner/AppDelegate.swift, android MainActivity.kt 와 같아야 함
class PlatformAppSettingsOpener implements AppSettingsOpener {
  const PlatformAppSettingsOpener();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.appSettings,
  );
  static const String _openMethodName = 'openAppSettings';

  @override
  Future<void> open() async {
    try {
      await _channel.invokeMethod<void>(_openMethodName);
      AppLogger.info('app settings', 'opened');
    } on Exception catch (error) {
      AppLogger.error('app settings', 'open failed', error: error);
    }
  }
}
