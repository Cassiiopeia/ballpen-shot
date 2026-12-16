import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';

/// 앱 저장 공간의 남은 바이트 (읽지 못하면 null > 확인 없이 진행, 복사 실패는 따로 잡음)
abstract interface class FreeDiskSpaceReader {
  Future<int?> readFreeBytes();
}

final freeDiskSpaceReaderProvider = Provider<FreeDiskSpaceReader>(
  (Ref ref) => const PlatformFreeDiskSpaceReader(),
);

/// 기기 상태 채널(readDeviceStatus)의 freeDiskMb 읽기 (iOS·Android가 같은 키)
class PlatformFreeDiskSpaceReader implements FreeDiskSpaceReader {
  const PlatformFreeDiskSpaceReader();

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.deviceStatus,
  );
  static const String _readDeviceStatusMethod = 'readDeviceStatus';
  static const String _freeDiskMegabytesKey = 'freeDiskMb';
  static const int _bytesPerMegabyte = 1024 * 1024;

  @override
  Future<int?> readFreeBytes() async {
    try {
      final Map<Object?, Object?>? status = await _channel
          .invokeMapMethod<Object?, Object?>(_readDeviceStatusMethod);
      final Object? freeMegabytes = status?[_freeDiskMegabytesKey];
      return freeMegabytes is num
          ? freeMegabytes.toInt() * _bytesPerMegabyte
          : null;
    } catch (_) {
      return null;
    }
  }
}
