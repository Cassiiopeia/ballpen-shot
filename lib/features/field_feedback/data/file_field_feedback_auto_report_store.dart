import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_report.dart';

/// 자동 전송 보관 파일: {앱 지원 폴더}/field_feedback_auto/pending/{열쇠 해시}.json, sent_keys.json(최근 보낸 열쇠)
/// 읽지 못하는 파일은 건너뜀
class FileFieldFeedbackAutoReportStore implements FieldFeedbackAutoReportStore {
  FileFieldFeedbackAutoReportStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _resolveSupportDirectory = resolveSupportDirectory;

  static const String directoryName = 'field_feedback_auto';
  static const String pendingDirectoryName = 'pending';
  static const String sentKeysFileName = 'sent_keys.json';
  static const String fileExtension = '.json';
  // 보낸 열쇠 보관 수 (오래된 것부터 버림, 같은 직전 파일을 다시 읽는 몇 번의 실행만 막으면 됨)
  static const int maximumSentKeyCount = 200;

  final Future<Directory> Function() _resolveSupportDirectory;

  @override
  Future<List<FieldFeedbackAutoReport>> readPending() async {
    final Directory directory = await _pendingDirectory();
    if (!await directory.exists()) return const <FieldFeedbackAutoReport>[];
    final List<FieldFeedbackAutoReport> reports = <FieldFeedbackAutoReport>[];
    await for (final FileSystemEntity entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith(fileExtension)) continue;
      final FieldFeedbackAutoReport? report = FieldFeedbackAutoReport.fromJson(
        _decodeOrNull(await entity.readAsString()),
      );
      if (report == null) continue;
      await _renameToCurrentHashName(entity, directory, report.eventKey);
      reports.add(report);
    }
    reports.sort(
      (FieldFeedbackAutoReport first, FieldFeedbackAutoReport second) =>
          first.createdAt.compareTo(second.createdAt),
    );
    return reports;
  }

  @override
  Future<void> savePending(FieldFeedbackAutoReport report) async {
    final Directory directory = await _pendingDirectory();
    await directory.create(recursive: true);
    await AtomicFileWriter.replaceString(
      _pendingFileOf(directory, report.eventKey),
      jsonEncode(report.toJson()),
    );
  }

  @override
  Future<void> removePending(String eventKey) async {
    final File file = _pendingFileOf(await _pendingDirectory(), eventKey);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<Set<String>> readSentEventKeys() async =>
      (await _readSentKeyList()).toSet();

  @override
  Future<void> addSentEventKey(String eventKey) async {
    final List<String> keys = await _readSentKeyList()
      ..remove(eventKey)
      ..add(eventKey);
    final List<String> keptKeys = keys.length > maximumSentKeyCount
        ? keys.sublist(keys.length - maximumSentKeyCount)
        : keys;
    final Directory directory = await _rootDirectory();
    await directory.create(recursive: true);
    await AtomicFileWriter.replaceString(
      File('${directory.path}/$sentKeysFileName'),
      jsonEncode(keptKeys),
    );
  }

  Future<List<String>> _readSentKeyList() async {
    final File file = File(
      '${(await _rootDirectory()).path}/$sentKeysFileName',
    );
    if (!await file.exists()) return <String>[];
    final Object? decoded = _decodeOrNull(await file.readAsString());
    return <String>[
      if (decoded is List<Object?>)
        for (final Object? key in decoded)
          if (key is String) key,
    ];
  }

  Future<Directory> _rootDirectory() async =>
      Directory('${(await _resolveSupportDirectory()).path}/$directoryName');

  Future<Directory> _pendingDirectory() async =>
      Directory('${(await _rootDirectory()).path}/$pendingDirectoryName');

  // 열쇠에 경로 문자(:, /, |)가 섞여 파일 이름은 해시로
  File _pendingFileOf(Directory directory, String eventKey) =>
      File('${directory.path}/${_stableHashOf(eventKey)}$fileExtension');

  // 옛 해시 이름(v0.39~v0.40, 64비트) 파일 > 현재 이름으로 이동 (removePending 이 찾도록)
  Future<void> _renameToCurrentHashName(
    File file,
    Directory directory,
    String eventKey,
  ) async {
    final File currentFile = _pendingFileOf(directory, eventKey);
    if (file.path != currentFile.path) await file.rename(currentFile.path);
  }

  /// 문자열 > 고정 16진 해시 (FNV-1a 32비트, 실행마다 같은 값)
  /// 64비트 정수 리터럴 없이 (웹 dart2js 컴파일 불가)
  static String _stableHashOf(String text) {
    const int fnvPrime = 0x01000193;
    const int unsigned32BitMask = 0xFFFFFFFF;
    int hash = 0x811c9dc5;
    for (final int codeUnit in utf8.encode(text)) {
      hash = ((hash ^ codeUnit) * fnvPrime) & unsigned32BitMask;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static Object? _decodeOrNull(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}
