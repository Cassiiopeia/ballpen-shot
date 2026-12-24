import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/core/storage/utf8_file_reader.dart';

/// 프로세스 단위 파일 보관 (앱 안 지원 폴더): 지금 프로세스 내용을 통째로 덮어쓰고, 시작할 때 직전 프로세스 파일로 넘김
/// 파일: {지원 폴더}/field_feedback/{현재 파일} > 다음 실행에서 {직전 파일}
class ProcessScopedFileStore {
  ProcessScopedFileStore({
    required Future<Directory> Function() resolveSupportDirectory,
    required String currentFileName,
    required String previousFileName,
  }) : _resolveSupportDirectory = resolveSupportDirectory,
       _currentFileName = currentFileName,
       _previousFileName = previousFileName;

  static const String _directoryName = 'field_feedback';

  final Future<Directory> Function() _resolveSupportDirectory;
  final String _currentFileName;
  final String _previousFileName;

  /// 지금 프로세스 파일을 직전 프로세스 파일로 넘기고 그 내용을 돌려줌 (없거나 깨졌으면 null)
  /// 지금 파일이 없으면(저장 전에 또 종료) 이전에 넘긴 파일을 그대로 읽음
  Future<String?> rotateAndReadPrevious() async {
    final Directory directory = await _ensureDirectory();
    final File currentFile = File('${directory.path}/$_currentFileName');
    final File previousFile = File('${directory.path}/$_previousFileName');
    if (await currentFile.exists()) await currentFile.rename(previousFile.path);
    if (!await previousFile.exists()) return null;
    try {
      return await readUtf8Text(previousFile);
    } on FormatException {
      return null;
    }
  }

  /// 지금 프로세스 내용 덮어쓰기 (중간 실패해도 기존 파일 유지)
  Future<void> writeCurrent(String contents) async {
    final Directory directory = await _ensureDirectory();
    await AtomicFileWriter.replaceString(
      File('${directory.path}/$_currentFileName'),
      contents,
    );
  }

  Future<Directory> _ensureDirectory() async {
    final Directory supportDirectory = await _resolveSupportDirectory();
    return Directory(
      '${supportDirectory.path}/$_directoryName',
    ).create(recursive: true);
  }
}
