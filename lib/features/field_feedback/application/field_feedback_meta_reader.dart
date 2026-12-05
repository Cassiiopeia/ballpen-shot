/// 세션 시작 정보 읽기 (서버 계약 권장 키): 기기, 앱, 영상
/// 못 읽은 값은 빼고 돌려줌 (예외 없음)
abstract interface class FieldFeedbackMetaReader {
  /// model, os, osVersion, cpuCores, freeMemoryMb, batteryPercent, thermalState
  Future<Map<String, Object?>> readDevice();

  /// version, buildNumber, commit, flavor
  Future<Map<String, Object?>> readApp();

  /// fileName, durationMs, width, height, fps, codec, sizeBytes, rotation
  Future<Map<String, Object?>> readVideo(String videoPath);
}
