/// 앱 설정값 저장소: 켬·끔 값, 선택값 문자열 읽기·쓰기 (구현은 파일 또는 메모리)
abstract interface class AppPreferenceStore {
  /// 저장된 값, 없으면 null
  Future<bool?> readBool(String preferenceKey);

  Future<void> writeBool(String preferenceKey, {required bool isEnabled});

  /// 저장된 선택값 (enum 이름 등), 없거나 문자열이 아니면 null
  Future<String?> readString(String preferenceKey);

  Future<void> writeString(String preferenceKey, String preferenceValue);
}

/// 메모리 설정값 저장소: 웹·시험용 (앱을 다시 켜면 사라짐)
class MemoryAppPreferenceStore implements AppPreferenceStore {
  final Map<String, Object> _preferenceByKey = <String, Object>{};

  @override
  Future<bool?> readBool(String preferenceKey) async {
    final Object? storedPreference = _preferenceByKey[preferenceKey];
    return storedPreference is bool ? storedPreference : null;
  }

  @override
  Future<void> writeBool(
    String preferenceKey, {
    required bool isEnabled,
  }) async {
    _preferenceByKey[preferenceKey] = isEnabled;
  }

  @override
  Future<String?> readString(String preferenceKey) async {
    final Object? storedPreference = _preferenceByKey[preferenceKey];
    return storedPreference is String ? storedPreference : null;
  }

  @override
  Future<void> writeString(String preferenceKey, String preferenceValue) async {
    _preferenceByKey[preferenceKey] = preferenceValue;
  }
}
