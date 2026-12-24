import 'dart:io';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_blank_checker.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot_thumbnail_frame.dart';

/// 미리보기 쓰기: 추출 > 파일 확인, 실패 허용
/// 미리보기는 영상에서 다시 만드는 파생 데이터 (없거나 검거나 장면이 다르면 지연 재생성)
class ShotThumbnailWriter {
  const ShotThumbnailWriter(this._extractor);

  final ShotThumbnailExtractor _extractor;

  // 기본 장면이 검을 때 다시 뽑을 시각: Android 는 가까운 키프레임을 주므로 초 단위로 건너뜀
  static const List<Duration> blankRetryTimes = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
  ];

  /// 사진이 없거나 검거나 장면이 달라진 샷 보충 (바뀐 것이 없으면 받은 색인 그대로)
  Future<ShotLibraryIndex> refreshStale(
    ShotLibraryIndex index, {
    required String Function(String shotId, Duration? frameTime)
    toThumbnailRelativePath,
    required String Function(String relativePath) toAbsolutePath,
  }) async {
    ShotLibraryIndex refreshedIndex = index;
    for (final Shot shot in index.shots) {
      final Shot refreshedShot = await refreshShot(
        shot,
        toThumbnailRelativePath: toThumbnailRelativePath,
        toAbsolutePath: toAbsolutePath,
      );
      if (identical(refreshedShot, shot)) continue;
      refreshedIndex = refreshedIndex.withShotReplaced(refreshedShot);
    }
    return refreshedIndex;
  }

  /// 샷 하나의 사진 확인: 없거나 검거나 바라는 장면과 다르면 새로 뽑아 교체 (바뀐 것이 없거나 실패면 받은 샷 그대로)
  Future<Shot> refreshShot(
    Shot shot, {
    required String Function(String shotId, Duration? frameTime)
    toThumbnailRelativePath,
    required String Function(String relativePath) toAbsolutePath,
  }) async {
    final Duration? desiredFrameTime = ShotThumbnailFrame.desiredTimeOf(
      shot.content,
    );
    final String? currentRelativePath = shot.thumbnailRelativePath;
    final bool isUpToDate =
        currentRelativePath != null &&
        shot.thumbnailFrameTime == desiredFrameTime &&
        !await ShotThumbnailBlankChecker.isBlank(
          toAbsolutePath(currentRelativePath),
        );
    if (isUpToDate) return shot;
    final String nextRelativePath = toThumbnailRelativePath(
      shot.id,
      desiredFrameTime,
    );
    final bool hasThumbnail = await write(
      videoPath: toAbsolutePath(shot.videoRelativePath),
      thumbnailPath: toAbsolutePath(nextRelativePath),
      frameTime: desiredFrameTime ?? ShotThumbnailFrame.defaultTime,
    );
    if (!hasThumbnail) return shot;
    // 이름이 달라진 옛 사진 삭제 (같은 이름이면 방금 덮어씀)
    if (currentRelativePath != null &&
        currentRelativePath != nextRelativePath) {
      await _deleteQuietly(toAbsolutePath(currentRelativePath));
    }
    return shot.withThumbnail(
      relativePath: nextRelativePath,
      frameTime: desiredFrameTime,
    );
  }

  /// 추출: 기본 장면이 검으면 뒤 시각으로 재시도 (모두 검으면 마지막 사진 유지)
  Future<bool> write({
    required String videoPath,
    required String thumbnailPath,
    Duration frameTime = ShotThumbnailFrame.defaultTime,
  }) async {
    // 끝 프레임 사진은 궤적 좌표가 그 장면 기준이라 다른 시각을 쓰지 않음
    final List<Duration> candidateTimes = <Duration>[
      frameTime,
      if (frameTime == ShotThumbnailFrame.defaultTime) ...blankRetryTimes,
    ];
    bool hasThumbnail = false;
    for (final Duration candidateTime in candidateTimes) {
      if (!await _extract(videoPath, thumbnailPath, candidateTime)) continue;
      hasThumbnail = true;
      if (!await ShotThumbnailBlankChecker.isBlank(thumbnailPath)) break;
    }
    return hasThumbnail;
  }

  Future<bool> _extract(
    String videoPath,
    String thumbnailPath,
    Duration frameTime,
  ) async {
    try {
      final bool isExtracted = await _extractor.extractThumbnail(
        videoPath: videoPath,
        thumbnailPath: thumbnailPath,
        frameTime: frameTime,
      );
      return isExtracted && await File(thumbnailPath).exists();
    } catch (error) {
      AppLogger.warning(
        'shot library thumbnail',
        'extract failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return false;
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library thumbnail',
        'old file delete failed',
        error: error.message,
      );
    }
  }
}
