import 'dart:typed_data';

/// dart:ffi 가 없는 플랫폼(웹): 직접 호출 지원 안 함 (android_native_heatmap_sessions.dart 와 같은 모양, #710)
class NativeSessionsClosedException implements Exception {
  const NativeSessionsClosedException();
}

class AndroidNativeHeatmapSessions {
  AndroidNativeHeatmapSessions({
    required this.inputName,
    required this.outputName,
    required this.sessionConfigs,
  });

  final String inputName;
  final String outputName;
  final Map<String, String> sessionConfigs;

  Future<Float32List> predict(
    String asset,
    Float32List frames,
    List<int> shape,
  ) => throw UnsupportedError('native ort sessions: unsupported platform');

  Future<void> close() async {}
}
