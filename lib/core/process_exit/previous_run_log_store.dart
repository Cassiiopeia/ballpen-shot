import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';

/// 직전 실행 로그 보관 (앱 안 지원 폴더, 기기 밖으로 나가지 않음, #491): 지금 실행 로그를 덮어쓰고, 시작할 때 직전 실행 파일로 넘김
/// 파일: {지원 폴더}/crash_report/app_log_current.txt > 다음 실행에서 app_log_previous.txt
class PreviousRunLogStore {
  PreviousRunLogStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _resolveSupportDirectory = resolveSupportDirectory;

  static const String _directoryName = 'crash_report';
  static const String _currentFileName = 'app_log_current.txt';
  static const String _previousFileName = 'app_log_previous.txt';

  final Future<Directory> Function() _resolveSupportDirectory;

  /// 지금 파일을 직전 실행 파일로 넘기고 그 줄을 돌려줌 (없으면 빈 목록)
  /// 지금 파일이 없으면(저장 전에 또 종료) 이전에 넘긴 파일을 그대로 읽음
  Future<List<String>> rotateAndReadPrevious() async {
    final Directory directory = await _ensureDirectory();
    final File currentFile = File('${directory.path}/$_currentFileName');
    final File previousFile = File('${directory.path}/$_previousFileName');
    if (await currentFile.exists()) await currentFile.rename(previousFile.path);
    if (!await previousFile.exists()) return const <String>[];
    return (await previousFile.readAsString()).split('\n');
  }

  /// 지금 실행 로그 덮어쓰기 (중간 실패해도 기존 파일 유지)
  Future<void> writeCurrent(List<String> lines) async {
    final Directory directory = await _ensureDirectory();
    await AtomicFileWriter.replaceString(
      File('${directory.path}/$_currentFileName'),
      lines.join('\n'),
    );
  }

  Future<Directory> _ensureDirectory() async {
    final Directory supportDirectory = await _resolveSupportDirectory();
    return Directory(
      '${supportDirectory.path}/$_directoryName',
    ).create(recursive: true);
  }
}
