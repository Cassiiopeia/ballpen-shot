import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 샷 파일 지우기: 샷 한 건의 파일, 복사하다 남은 반쪽 영상 (실패해도 계속)
class ShotFileRemover {
  const ShotFileRemover({
    required String Function(String relativePath) toAbsolutePath,
    required File Function(String shotId) analysisJudgementFileOf,
  }) : _toAbsolutePath = toAbsolutePath,
       _analysisJudgementFileOf = analysisJudgementFileOf;

  final String Function(String relativePath) _toAbsolutePath;
  final File Function(String shotId) _analysisJudgementFileOf;

  /// 영상 사본·HDR 보존 원본·미리보기·분석 판단값 삭제
  Future<void> deleteShotFiles(Shot shot) => _deleteAll(<File>[
    File(_toAbsolutePath(shot.videoRelativePath)),
    ..._spareFilesOf(shot),
  ]);

  /// 없어도 샷이 되살아나는 파일만 삭제: HDR 보존 원본·미리보기·분석 판단값
  /// 영상이 없는 샷(HDR 교체가 끊김)의 보존 원본은 남은 유일한 영상이라 남김
  Future<void> deleteSpareFiles(List<Shot> shots) async {
    for (final Shot shot in shots) {
      final bool hasVideo = await File(
        _toAbsolutePath(shot.videoRelativePath),
      ).exists();
      await _deleteAll(<File>[
        for (final File file in _spareFilesOf(shot))
          if (hasVideo || !file.path.endsWith(Shot.hdrOriginalSuffix)) file,
      ]);
    }
  }

  List<File> _spareFilesOf(Shot shot) {
    final String? thumbnailPath = shot.thumbnailRelativePath;
    return <File>[
      File(
        _toAbsolutePath('${shot.videoRelativePath}${Shot.hdrOriginalSuffix}'),
      ),
      if (thumbnailPath != null) File(_toAbsolutePath(thumbnailPath)),
      _analysisJudgementFileOf(shot.id),
    ];
  }

  Future<void> _deleteAll(List<File> files) async {
    for (final File file in files) {
      try {
        if (await file.exists()) await file.delete();
      } on FileSystemException catch (error) {
        AppLogger.warning(
          'shot library delete',
          'file delete failed',
          error: error.message,
        );
      }
    }
  }

  /// 지난 실행이 복사 중에 꺼져 남은 반쪽 영상(.part) 삭제
  static Future<void> deletePartialFiles(
    Directory shotsDirectory,
    String partialFileSuffix,
  ) async {
    try {
      await for (final FileSystemEntity entity in shotsDirectory.list()) {
        if (entity is File && entity.path.endsWith(partialFileSuffix)) {
          await entity.delete();
        }
      }
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library delete',
        'partial video sweep failed',
        error: error,
      );
    }
  }
}
