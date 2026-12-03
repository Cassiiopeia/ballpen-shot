import 'dart:io';

/// 파일 통째 교체 쓰기: 임시 파일에 전부 쓴 뒤 rename (중간 실패 시 기존 파일 유지)
abstract final class AtomicFileWriter {
  // 쓰는 중인 임시 파일 접미사: {대상 파일}.tmp
  static const String temporaryFileSuffix = '.tmp';

  static File temporaryFileFor(File target) =>
      File('${target.path}$temporaryFileSuffix');

  static Future<void> replaceString(File target, String contents) async {
    final File temporaryFile = temporaryFileFor(target);
    await temporaryFile.writeAsString(contents, flush: true);
    await temporaryFile.rename(target.path);
  }
}
