import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';

/// 파일 설정값 저장소: {앱 지원 폴더}/preferences.json 한 파일에 키별 값 보관
/// 쓰기는 임시 파일 > rename 교체 (중간 실패 시 기존 값 유지)
class FileAppPreferenceStore implements AppPreferenceStore {
  FileAppPreferenceStore({required this.resolveDirectory});

  // 설정 파일 이름
  static const String preferenceFileName = 'preferences.json';

  final Future<Directory> Function() resolveDirectory;

  @override
  Future<bool?> readBool(String preferenceKey) async {
    final Object? storedPreference = (await _readAll())[preferenceKey];
    return storedPreference is bool ? storedPreference : null;
  }

  @override
  Future<void> writeBool(String preferenceKey, {required bool isEnabled}) =>
      _writeValue(preferenceKey, isEnabled);

  @override
  Future<String?> readString(String preferenceKey) async {
    final Object? storedPreference = (await _readAll())[preferenceKey];
    return storedPreference is String ? storedPreference : null;
  }

  @override
  Future<void> writeString(String preferenceKey, String preferenceValue) =>
      _writeValue(preferenceKey, preferenceValue);

  // 앞선 쓰기의 끝 (동시에 쓰면 서로의 값을 덮어쓰므로 한 줄로 이어 실행)
  Future<void> _previousWrite = Future<void>.value();

  /// 키 하나 쓰기: 앞선 쓰기가 끝난 뒤 실행 (성공·실패 공통으로 다음 쓰기를 막지 않음)
  Future<void> _writeValue(String preferenceKey, Object preferenceValue) {
    final Future<void> currentWrite = _previousWrite
        .catchError((Object _) {})
        .then((_) => _replaceValue(preferenceKey, preferenceValue));
    _previousWrite = currentWrite;
    return currentWrite;
  }

  /// 전체 읽기 > 값 교체 > 파일 교체
  Future<void> _replaceValue(
    String preferenceKey,
    Object preferenceValue,
  ) async {
    final Map<String, Object?> preferences = await _readAll()
      ..[preferenceKey] = preferenceValue;
    await AtomicFileWriter.replaceString(
      await _resolveFile(),
      jsonEncode(preferences),
    );
  }

  /// 전체 값 읽기: 파일 없음·깨진 파일 > 빈 값
  Future<Map<String, Object?>> _readAll() async {
    final File preferenceFile = await _resolveFile();
    if (!await preferenceFile.exists()) return <String, Object?>{};
    try {
      // 바이트로 읽어 해석: readAsString 은 깨진 UTF-8 에 FileSystemException 을 던져 설정 저장까지 막힘
      final Object? decoded = jsonDecode(
        utf8.decode(await preferenceFile.readAsBytes()),
      );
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
