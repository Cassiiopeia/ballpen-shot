import 'app_version.dart';

// 필수 버전으로 인정하는 모양 (1~4자리 점 표기)
final RegExp _versionPattern = RegExp(r'^\d+(\.\d+){0,3}$');

/// 소유자가 정하는 업데이트 정책 (레포 루트 app_update.json)
/// 필수 판정은 그 판이 스토어에 실제로 공개된 것을 확인했을 때만, 말이 안 되는 값은 없는 것으로 봄
class AppUpdatePolicy {
  const AppUpdatePolicy({
    this.minimumSupportedVersion,
    this.minimumSupportedAndroidVersionCode,
  });

  static const String _minimumVersionKey = 'minimumSupportedVersion';
  static const String _minimumAndroidCodeKey =
      'minimumSupportedAndroidVersionCode';

  // iOS: 버전 이름
  final String? minimumSupportedVersion;
  // Android: versionCode (Play 는 새 판의 버전 이름을 알려 주지 않음)
  final int? minimumSupportedAndroidVersionCode;

  /// 형식이 다른 값은 없는 것으로 봄
  factory AppUpdatePolicy.fromJson(Object? json) {
    if (json is! Map) return const AppUpdatePolicy();
    final Object? version = json[_minimumVersionKey];
    final Object? androidCode = json[_minimumAndroidCodeKey];
    return AppUpdatePolicy(
      minimumSupportedVersion:
          version is String && _versionPattern.hasMatch(version)
          ? version
          : null,
      minimumSupportedAndroidVersionCode: androidCode is int
          ? androidCode
          : null,
    );
  }

  /// iOS: 설치 < 필수 <= 스토어 공개판
  bool isRequiredForVersion({
    required String installedVersion,
    required String storeVersion,
  }) {
    final String? minimum = minimumSupportedVersion;
    return minimum != null &&
        isVersionLower(installedVersion, minimum) &&
        !isVersionLower(storeVersion, minimum);
  }

  /// Android: 설치 < 필수 <= Play 공개판
  bool isRequiredForVersionCode({
    required int? installedCode,
    required int? storeCode,
  }) {
    final int? minimum = minimumSupportedAndroidVersionCode;
    return minimum != null &&
        installedCode != null &&
        storeCode != null &&
        installedCode < minimum &&
        minimum <= storeCode;
  }
}
