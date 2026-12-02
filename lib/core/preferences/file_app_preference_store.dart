import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';

/// 파일 설정값 저장소: {앱 지원 폴더}/preferences.json 한 파일에 키별 값 보관
/// 쓰기는 임시 파일 > rename 교체 (중간 실패 시 기존 값 유지)
class FileAppPreferenceStore implements AppPreferenceStore {
  FileAppPreferenceStore({required this.resolveDirectory});

  // 설정 파일 이름, 쓰는 중인 임시 파일 접미사
  static const String preferenceFileName = 'preferences.json';
  static const String temporaryFileSuffix = '.tmp';

  final Future<Directory> Function() resolveDirectory;

  @override
  Future<bool?> readBool(String preferenceKey) async {
    final Object? storedPreference = (await _readAll())[preferenceKey];
    return storedPreference is bool ? storedPreference : null;
  }

  @override
  Future<void> writeBool(
    String preferenceKey, {
    required bool isEnabled,
  }) async {
    final Map<String, Object?> preferences = await _readAll()
      ..[preferenceKey] = isEnabled;
    final File preferenceFile = await _resolveFile();
    final File temporaryFile = File(
      '${preferenceFile.path}$temporaryFileSuffix',
    );
    await temporaryFile.writeAsString(jsonEncode(preferences), flush: true);
    await temporaryFile.rename(preferenceFile.path);
  }

  /// 전체 값 읽기: 파일 없음·깨진 파일 > 빈 값
  Future<Map<String, Object?>> _readAll() async {
    final File preferenceFile = await _resolveFile();
    if (!await preferenceFile.exists()) return <String, Object?>{};
    try {
      final Object? decoded = jsonDecode(await preferenceFile.readAsString());
      return decoded is Map<String, Object?> ? decoded : <String, Object?>{};
    } on FormatException {
      return <String, Object?>{};
    }
  }

  Future<File> _resolveFile() async {
    final Directory directory = await resolveDirectory();
    return File('${directory.path}/$preferenceFileName');
  }
}
