import 'package:flutter/services.dart';

/// 고른 영상을 기기로 복사하는 중인 파일 선택기에 "남은 복사 멈춤" 알리기
/// iOS(file_picker_darwin 포크)만 멈춤, Android 선택기는 복사가 끝나야 돌아옴 (플러그인에 없는 메서드는 무시)
abstract final class PickCopyCanceller {
  static const MethodChannel _channel = MethodChannel(
    'miguelruivo.flutter.plugins.filepicker',
  );
  static const String _cancelCopyMethod = 'cancelPickCopy';

  static Future<void> cancel() async {
    try {
      await _channel.invokeMethod<void>(_cancelCopyMethod);
    } on MissingPluginException {
      // Android 등: 멈출 방법 없음
    } on PlatformException {
      // 복사 중이 아님
    }
  }
}
