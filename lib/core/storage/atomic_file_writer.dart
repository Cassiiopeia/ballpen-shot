import 'dart:io';

/// 파일 통째 교체 쓰기: 임시 파일에 전부 쓴 뒤 rename (중간 실패 시 기존 파일 유지)
abstract final class AtomicFileWriter {
  // 쓰는 중인 임시 파일 접미사: {대상 파일}.tmp
  static const String temporaryFileSuffix = '.tmp';

  static File temporaryFileFor(File target) =>
      File('${target.path}$temporaryFileSuffix');

  /// beforeReplace: 임시 파일을 다 쓴 뒤, 바꾸기 직전 (던지면 기존 파일 유지)
  static Future<void> replaceString(
    File target,
    String contents, {
    Future<void> Function(File temporaryFile)? beforeReplace,
  }) async {
    final File temporaryFile = temporaryFileFor(target);
    // 폴더가 아직 없으면 임시 파일 쓰기가 PathNotFoundException 으로 실패 (#490)
    await target.parent.create(recursive: true);
    await temporaryFile.writeAsString(contents, flush: true);
    await beforeReplace?.call(temporaryFile);
    await temporaryFile.rename(target.path);
  }
}
