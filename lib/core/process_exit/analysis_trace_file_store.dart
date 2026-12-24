import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';

/// 앱이 켜져 있는 동안 하나만 씀 (직전 실행 한 줄을 덮어쓰기 전에 읽는 순서 보장)
final analysisTraceFileStoreProvider = Provider<AnalysisTraceFileStore>(
  (Ref ref) => AnalysisTraceFileStore(
    resolveSupportDirectory: getApplicationSupportDirectory,
  ),
);

/// 분석 끊김 추적 파일 2개: 지금 분석의 진행 한 줄(덮어씀), 마지막으로 끊긴 분석 기록(다음 끊김까지 남음)
/// 모든 작업은 한 줄로 이어 실행, 첫 작업이 직전 실행의 진행 한 줄을 먼저 가져감
class AnalysisTraceFileStore {
  AnalysisTraceFileStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _resolveSupportDirectory = resolveSupportDirectory;

  // {앱 지원 폴더}/crash_report/ (previous_run_log_store.dart 와 같은 폴더)
  static const String _directoryName = 'crash_report';
  static const String _progressFileName = 'analysis_progress.txt';
  static const String _interruptedFileName = 'interrupted_analysis.json';
  static const String _logTag = 'analysis trace';

  final Future<Directory> Function() _resolveSupportDirectory;
  late final Future<String?> _previousProgressLine = _takeProgressLine();
  late Future<void> _lastWrite = _previousProgressLine.then((_) {});

  /// 직전 실행이 지우지 못한 진행 한 줄 (분석 도중 끊김이 아니면 null)
  Future<String?> readPreviousProgressLine() => _previousProgressLine;

  /// 진행 한 줄 덮어쓰기
  Future<void> writeProgressLine(String line) =>
      _enqueue('progress write', () async {
        await AtomicFileWriter.replaceString(
          await _resolveFile(_progressFileName),
          line,
        );
      });

  /// 분석 끝·정상 종료: 진행 한 줄 지움
  Future<void> clearProgressLine() => _enqueue('progress clear', () async {
    final File file = await _resolveFile(_progressFileName);
    if (await file.exists()) await file.delete();
  });

  Future<void> writeInterruptedRecord(String encodedRecord) =>
      _enqueue('record write', () async {
        await AtomicFileWriter.replaceString(
          await _resolveFile(_interruptedFileName),
          encodedRecord,
        );
      });

  /// 마지막으로 끊긴 분석 기록 (없거나 읽지 못하면 null)
  Future<String?> readInterruptedRecord() async {
    await _lastWrite;
    return _readIfExists(_interruptedFileName);
  }

  Future<String?> _takeProgressLine() async {
    final String? line = await _readIfExists(_progressFileName);
    if (line == null) return null;
    try {
      await (await _resolveFile(_progressFileName)).delete();
    } catch (error) {
      _logFailure('progress take', error);
    }
    return line;
  }

  Future<String?> _readIfExists(String fileName) async {
    try {
      final File file = await _resolveFile(fileName);
      return await file.exists() ? await file.readAsString() : null;
    } catch (error) {
      _logFailure('read', error);
      return null;
    }
  }

  Future<void> _enqueue(String actionName, Future<void> Function() action) {
    return _lastWrite = _lastWrite.then((_) async {
      try {
        await action();
      } catch (error) {
        _logFailure(actionName, error);
      }
    });
  }

  void _logFailure(String actionName, Object error) => AppLogger.warning(
    _logTag,
    '$actionName failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );

  Future<File> _resolveFile(String fileName) async {
    final Directory supportDirectory = await _resolveSupportDirectory();
    return File('${supportDirectory.path}/$_directoryName/$fileName');
  }
}
