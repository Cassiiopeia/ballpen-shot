// AOT 하네스용 flutter/services 대체 (실패 분류용 예외 타입, 네이티브 없는 채널)
class PlatformException implements Exception {}
class MissingPluginException implements Exception {}
// 메모리 예산 채널(#223) 대체: 하네스에는 네이티브 없음 > 예산 모름
class MethodCall { MethodCall(this.method, [this.arguments]); final String method; final Object? arguments; }
class MethodChannel {
  const MethodChannel(this.name);
  final String name;
  Future<Map<K, V>?> invokeMapMethod<K, V>(String method, [Object? arguments]) async => throw MissingPluginException();
  void setMethodCallHandler(Future<dynamic> Function(MethodCall call)? handler) {}
}
