import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/video_import/application/free_disk_space_reader.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';

/// 영상 하나를 넣은 결과: savedAsShot 보관함에 샷으로 저장, analyzedOnly 보관함이 없는 환경이라 분석만, saveFailed 저장 실패
enum ImportedVideoResult { savedAsShot, analyzedOnly, saveFailed }

/// 고른 영상 하나씩 보관함에 넣기: 취소 확인 > 빈 공간 확인 > 넣기 > 기기로 가져온 임시 사본 지우기
/// 취소·공간 부족이면 남은 영상의 임시 사본도 지우고 멈춤 (이미 들어온 영상은 그대로)
class VideoImportRunner {
  VideoImportRunner({
    required this.notifier,
    required this.diskSpaceReader,
    required this.importOne,
    required this.isActive,
  });

  static const String _logTag = 'video import';
  // 영상 크기 말고도 남겨 둘 여유 (보관함 사본 + 미리보기 + 분석 임시 파일)
  static const int reserveFreeBytes = 500 * 1024 * 1024;

  final VideoImportNotifier notifier;
  final FreeDiskSpaceReader diskSpaceReader;
  // 영상 하나 넣기 (저장 실패는 조용히 분석으로 넘기지 않고 결과로 알림, #499)
  final Future<ImportedVideoResult> Function(String sourceVideoPath) importOne;
  // 상태를 쓸 수 있는 동안만 true (제공자가 닫히면 멈춤)
  final bool Function() isActive;

  /// 넣기 흐름 전체: 개수 확정 > 영상마다 처리 > 끝 / 취소 / 공간 부족
  Future<void> run(List<String> sourceVideoPaths) async {
    try {
      await _runEach(sourceVideoPaths);
    } catch (_) {
      // 예상 못 한 실패에도 줄이 멈춰 남지 않게 (이미 들어온 영상은 그대로)
      if (isActive()) await notifier.finish();
      rethrow;
    }
  }

  Future<void> _runEach(List<String> sourceVideoPaths) async {
    await notifier.beginImporting(sourceVideoPaths.length);
    for (int index = 0; index < sourceVideoPaths.length; index++) {
      if (!isActive()) return;
      if (notifier.isCancelRequested) {
        await _stopWith(sourceVideoPaths, index, notifier.finishCancelled);
        return;
      }
      if (await _isLowOnSpaceFor(sourceVideoPaths[index])) {
        AppLogger.warning(_logTag, 'stopped : low disk space at $index');
        await _stopWith(sourceVideoPaths, index, notifier.finishForLowSpace);
        return;
      }
      final ImportedVideoResult importedVideoResult = await importOne(
        sourceVideoPaths[index],
      );
      if (!isActive()) return;
      if (importedVideoResult == ImportedVideoResult.saveFailed) {
        AppLogger.warning(_logTag, 'stopped : save failed at $index');
        await _stopWith(sourceVideoPaths, index, notifier.finishForSaveFailure);
        return;
      }
      // 샷이 만들어졌을 때만 임시 사본을 지움 (샷 없이 분석하는 영상은 그 파일을 씀)
      if (importedVideoResult == ImportedVideoResult.savedAsShot) {
        await deleteTemporaryCopy(sourceVideoPaths[index]);
      }
      await notifier.markImported();
    }
    await notifier.finish();
  }

  Future<void> _stopWith(
    List<String> sourceVideoPaths,
    int firstUnimportedIndex,
    Future<void> Function() finishNotice,
  ) async {
    for (final String path in sourceVideoPaths.skip(firstUnimportedIndex)) {
      await deleteTemporaryCopy(path);
    }
    await finishNotice();
  }

  /// 영상 크기 + 여유보다 빈 공간이 적은지 (읽지 못하면 아니라고 보고 진행)
  Future<bool> _isLowOnSpaceFor(String sourceVideoPath) async {
    final int? freeBytes = await diskSpaceReader.readFreeBytes();
    if (freeBytes == null) return false;
    try {
      final int videoBytes = await File(sourceVideoPath).length();
      return freeBytes < videoBytes + reserveFreeBytes;
    } catch (_) {
      return false;
    }
  }

  /// 기기로 가져올 때 만든 임시 사본 지우기 (임시 폴더 안 파일만, 실패는 무시)
  static Future<void> deleteTemporaryCopy(String path) async {
    final String temporaryDirectoryPath = Directory.systemTemp.path;
    if (!path.startsWith(temporaryDirectoryPath)) return;
    try {
      final File file = File(path);
      await file.delete();
      final Directory parent = file.parent;
      // 영상마다 만든 하위 폴더가 비면 같이 지움
      if (parent.path != temporaryDirectoryPath && parent.listSync().isEmpty) {
        await parent.delete();
      }
    } catch (_) {}
  }
}
