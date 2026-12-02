import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// E2E 입력 영상 폴더: 앱 문서 폴더/e2e_inputs (simctl·adb push 로 영상을 넣음, 시험에서는 임시 폴더로 교체)
final devE2eInputDirectoryResolverProvider =
    Provider<Future<Directory> Function()>((Ref ref) {
      return () async => Directory(
        '${(await getApplicationDocumentsDirectory()).path}/${DevE2eInputs.directoryName}',
      );
    });

/// E2E 입력 영상 목록 (파일 이름순, 폴더가 없거나 웹이면 빈 목록)
final devE2eInputFilesProvider = FutureProvider.autoDispose<List<File>>((
  Ref ref,
) async {
  if (kIsWeb) return const <File>[];
  final Directory directory = await ref.watch(
    devE2eInputDirectoryResolverProvider,
  )();
  if (!await directory.exists()) return const <File>[];
  return DevE2eInputs.listVideoFiles(directory);
});

/// E2E 입력 폴더 규칙
abstract final class DevE2eInputs {
  // 앱 문서 폴더 아래 폴더 이름
  static const String directoryName = 'e2e_inputs';
  // 영상으로 보는 확장자
  static const Set<String> videoExtensions = <String>{'.mp4', '.mov', '.m4v'};

  /// 폴더 안 영상 파일 (이름순)
  static Future<List<File>> listVideoFiles(Directory directory) async {
    final List<File> files = <File>[
      await for (final FileSystemEntity entity in directory.list())
        if (entity is File && _isVideoPath(entity.path)) entity,
    ];
    files.sort((File first, File second) => first.path.compareTo(second.path));
    return files;
  }

  static bool _isVideoPath(String path) {
    final int dotPosition = path.lastIndexOf('.');
    return dotPosition >= 0 &&
        videoExtensions.contains(path.substring(dotPosition).toLowerCase());
  }
}
