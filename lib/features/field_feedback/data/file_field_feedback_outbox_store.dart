import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_outbox.dart';

/// 못 보낸 세션 보관 파일: {앱 지원 폴더}/field_feedback_outbox/{로컬 세션 id}.json
/// 읽지 못하는 파일은 건너뜀 (다음 저장에서 덮어씀)
class FileFieldFeedbackOutboxStore implements FieldFeedbackOutboxStore {
  FileFieldFeedbackOutboxStore({
    required Future<Directory> Function() resolveSupportDirectory,
  }) : _resolveSupportDirectory = resolveSupportDirectory;

  static const String directoryName = 'field_feedback_outbox';
  static const String fileExtension = '.json';

  final Future<Directory> Function() _resolveSupportDirectory;

  @override
  Future<List<FieldFeedbackOutboxEntry>> readAll() async {
    final Directory directory = await _directory();
    if (!await directory.exists()) return const <FieldFeedbackOutboxEntry>[];
    final List<FieldFeedbackOutboxEntry> entries = <FieldFeedbackOutboxEntry>[];
    await for (final FileSystemEntity entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith(fileExtension)) continue;
      final FieldFeedbackOutboxEntry? entry = FieldFeedbackOutboxEntry.fromJson(
        _decodeOrNull(await entity.readAsString()),
      );
      if (entry != null) entries.add(entry);
    }
    return entries;
  }

  @override
  Future<void> save(FieldFeedbackOutboxEntry entry) async {
    final Directory directory = await _directory();
    await directory.create(recursive: true);
    await AtomicFileWriter.replaceString(
      _fileOf(directory, entry.localSessionId),
      jsonEncode(entry.toJson()),
    );
  }

  @override
  Future<void> remove(String localSessionId) async {
    final File file = _fileOf(await _directory(), localSessionId);
    if (await file.exists()) await file.delete();
  }

  Future<Directory> _directory() async =>
      Directory('${(await _resolveSupportDirectory()).path}/$directoryName');

  File _fileOf(Directory directory, String localSessionId) =>
      File('${directory.path}/$localSessionId$fileExtension');

  static Object? _decodeOrNull(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}
