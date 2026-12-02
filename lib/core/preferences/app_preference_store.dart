/// 앱 설정값 저장소: 켬·끔 값 읽기·쓰기 (구현은 파일 또는 메모리)
abstract interface class AppPreferenceStore {
  /// 저장된 값, 없으면 null
  Future<bool?> readBool(String preferenceKey);

  Future<void> writeBool(String preferenceKey, {required bool isEnabled});
}

/// 메모리 설정값 저장소: 웹·시험용 (앱을 다시 켜면 사라짐)
class MemoryAppPreferenceStore implements AppPreferenceStore {
  final Map<String, bool> _isEnabledByKey = <String, bool>{};

  @override
  Future<bool?> readBool(String preferenceKey) async =>
      _isEnabledByKey[preferenceKey];

  @override
  Future<void> writeBool(
    String preferenceKey, {
    required bool isEnabled,
  }) async {
    _isEnabledByKey[preferenceKey] = isEnabled;
  }
}
