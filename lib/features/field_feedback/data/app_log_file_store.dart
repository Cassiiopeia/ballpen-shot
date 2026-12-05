import 'dart:io';

import 'package:ballpen_shot/features/field_feedback/data/process_scoped_file_store.dart';

/// 앱 로그 파일 보관 (앱 안 지원 폴더): 지금 프로세스 로그를 통째로 덮어쓰고, 시작할 때 직전 프로세스 로그로 넘김
/// 파일: {지원 폴더}/field_feedback/app_log_current.txt > 다음 실행에서 app_log_previous.txt
class AppLogFileStore {
  AppLogFileStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _fileStore = ProcessScopedFileStore(
         resolveSupportDirectory: resolveSupportDirectory,
         currentFileName: 'app_log_current.txt',
         previousFileName: 'app_log_previous.txt',
       );

  final ProcessScopedFileStore _fileStore;

  /// 지금 프로세스 로그를 직전 프로세스 로그로 넘기고 그 줄을 돌려줌
  Future<List<String>> rotateAndReadPrevious() async {
    final String? previousContents = await _fileStore.rotateAndReadPrevious();
    return previousContents == null
        ? const <String>[]
        : previousContents.split('\n');
  }

  /// 지금 프로세스 로그 덮어쓰기 (중간 실패해도 기존 파일 유지)
  Future<void> writeCurrent(List<String> lines) =>
      _fileStore.writeCurrent(lines.join('\n'));
}
