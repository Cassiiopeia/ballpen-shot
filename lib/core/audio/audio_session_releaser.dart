import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';

/// 앱이 켜 둔 오디오 세션 끄기 (iOS), 다른 앱의 소리는 그대로
class AudioSessionReleaser {
  const AudioSessionReleaser();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.audioSession,
  );
  static const String _releaseMethod = 'releaseAudioSession';

  /// 꺼졌으면 true, 켜고 끄는 세션이 없는 플랫폼도 true
  Future<bool> release() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    return await _channel.invokeMethod<bool>(_releaseMethod) ?? false;
  }
}
