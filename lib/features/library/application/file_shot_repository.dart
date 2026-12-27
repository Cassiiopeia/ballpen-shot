import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_judgement_file.dart';
import 'package:ballpen_shot/features/library/application/shot_file_remover.dart';
import 'package:ballpen_shot/features/library/application/shot_hdr_swap_recovery.dart';
import 'package:ballpen_shot/features/library/application/shot_index_file.dart';
import 'package:ballpen_shot/features/library/application/shot_orphan_files.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/application/shot_video_color_converter.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_writer.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot_thumbnail_frame.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 파일 저장소: 문서 폴더 아래 shots/ 에 영상 사본·미리보기·색인·분석 판단값 보관
/// 모든 작업은 한 줄로 세워 순서대로 실행
class FileShotRepository implements ShotRepository {
  FileShotRepository({
    required Future<Directory> Function() resolveDocumentsDirectory,
    required ShotThumbnailExtractor thumbnailExtractor,
    ShotVideoInfoReader? videoInfoReader,
    ShotVideoColorConverter? videoColorConverter,
    DateTime Function() readNow = DateTime.now,
  }) : _resolveDocumentsDirectory = resolveDocumentsDirectory,
       _thumbnailWriter = ShotThumbnailWriter(thumbnailExtractor),
       _videoInfoReader = videoInfoReader,
       _videoColorConverter = videoColorConverter,
       _readNow = readNow;

  // 저장 폴더: {문서 폴더}/shots
  static const String shotsDirectoryName = 'shots';
  // 색인: {문서 폴더}/shots/index.json
  static const String indexFileName = 'index.json';
  // 미리보기: shots/{id}.jpg
  static const String thumbnailFileExtension = 'jpg';
  // 확장자를 알 수 없는 영상에 쓰는 확장자
  static const String fallbackVideoFileExtension = 'mp4';
  // 복사 중인 영상 임시 이름 끝 (shots/{id}.mp4.part): 끝나면 이름 변경, 앱이 꺼지면 다음 실행에 삭제
  static const String partialFileSuffix = '.part';
  // 변환 전 HDR 원본 보존 이름: shots/{id}.mp4.hdr_original
  static const String hdrOriginalSuffix = Shot.hdrOriginalSuffix;
  static const int _maximumVideoFileExtensionLength = 5;
  static const String _shotIdPrefix = 'shot';
  // id 끝 난수 범위 (16진수 4자리)
  static const int _shotIdRandomRange = 0x10000;

  final Future<Directory> Function() _resolveDocumentsDirectory;
  final ShotThumbnailWriter _thumbnailWriter;
  // null: 영상 정보를 읽지 않음 (정보 보기를 처음 열 때 채움)
  final ShotVideoInfoReader? _videoInfoReader;
  // null: HDR 영상도 원본 그대로 복사
  final ShotVideoColorConverter? _videoColorConverter;
  final DateTime Function() _readNow;
  final Random _random = Random();

  String? _storageRootPath;
  ShotIndexFile? _indexFile;
  ShotLibraryIndex _index = ShotLibraryIndex.empty;
  Future<void> _lastOperation = Future<void>.value();

  @override
  String? get storageRootPath => _storageRootPath;

  @override
  Future<ShotLibraryIndex> loadIndex() => _runInOrder(() async => _index);

  @override
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    ShotAnalysis? analysis,
    bool isDailyAnalysisUncounted = false,
  }) {
    return _runInOrder(() async {
      final DateTime now = _readNow();
      final String shotId = _createShotId(now);
      final String videoRelativePath =
          '$shotsDirectoryName/$shotId.${_readVideoFileExtension(sourceVideoPath)}';
      final String thumbnailRelativePath = _thumbnailRelativePath(shotId, null);

      // 색인 파일이 없으면 먼저 만듦: 저장 중 꺼진 첫 샷도 다음 실행에 정리 대상
      await _indexFile!.writeIfMissing(_index);

      // 영상 복사 > 미리보기 추출 > 영상 정보 읽기 (둘 다 실패 허용)
      await _storeVideoAtomically(
        sourceVideoPath,
        _toAbsolutePath(videoRelativePath),
      );
      final bool hasThumbnail = await _thumbnailWriter.write(
        videoPath: _toAbsolutePath(videoRelativePath),
        thumbnailPath: _toAbsolutePath(thumbnailRelativePath),
      );
      final ShotVideoInfo? videoInfo = await _readVideoInfoOrNull(
        _toAbsolutePath(videoRelativePath),
      );
      final Shot shot = Shot(
        id: shotId,
        videoRelativePath: videoRelativePath,
        thumbnailRelativePath: hasThumbnail ? thumbnailRelativePath : null,
        videoAspectRatio: videoAspectRatio,
        videoInfo: videoInfo,
        content: content,
        analysis: analysis,
        isDailyAnalysisUncounted: isDailyAnalysisUncounted,
        createdAt: now,
        updatedAt: now,
      );
      // 카메라가 따라간 궤적이 이미 있으면 끝 프레임 사진으로 교체
      final Shot shotWithFrame = await _refreshThumbnail(shot);

      // 색인 기록 실패 시 복사한 파일 정리
      try {
        return await _replaceIndex(_index.withShotAdded(shotWithFrame));
      } catch (_) {
        await _fileRemover.deleteShotFiles(shotWithFrame);
        rethrow;
      }
    });
  }

  @override
  Future<ShotLibraryIndex> updateShot(String shotId, ShotChange change) {
    return _runInOrder(() async {
      final Shot changedShot = change(_requireShot(shotId), _readNow());
      // 궤적이 바뀌어 바라는 장면이 달라졌으면 사진 교체
      return _replaceIndex(
        _index.withShotReplaced(await _refreshThumbnail(changedShot)),
      );
    });
  }

  @override
  Future<ShotLibraryIndex> updateShots(Set<String> shotIds, ShotChange change) {
    return _runInOrder(() {
      final DateTime now = _readNow();
      ShotLibraryIndex nextIndex = _index;
      for (final Shot shot in _index.shots) {
        if (shotIds.contains(shot.id)) {
          nextIndex = nextIndex.withShotReplaced(change(shot, now));
        }
      }
      return _replaceIndex(nextIndex);
    });
  }

  @override
  Future<ShotLibraryIndex> setFavorite(
    String shotId, {
    required bool isFavorite,
  }) {
    return _runInOrder(
      () => _replaceIndex(
        _index.withShotReplaced(
          _requireShot(shotId).copyWith(isFavorite: isFavorite),
        ),
      ),
    );
  }

  @override
  Future<ShotLibraryIndex> convertStoredVideoToSdrIfHdr(String shotId) {
    return _runInOrder(() async {
      final ShotVideoColorConverter? colorConverter = _videoColorConverter;
      final Shot? shot = _index.findShot(shotId);
      if (colorConverter == null || shot == null) return _index;
      final String videoPath = _toAbsolutePath(shot.videoRelativePath);
      final String partialPath = '$videoPath$partialFileSuffix';
      // HDR 가 아니거나 변환 실패면 그대로 (변환기는 오류를 던지지 않음)
      final bool isConverted = await colorConverter.convertToSdr(
        sourcePath: videoPath,
        outputPath: partialPath,
      );
      if (!isConverted || !await File(partialPath).exists()) {
        await _deleteQuietly(partialPath);
        return _index;
      }
      // 원본 보존 후 같은 이름으로 SDR 사본 교체 (원본 이름 변경이 실패하면 사본만 버림)
      try {
        await File(videoPath).rename('$videoPath$hdrOriginalSuffix');
        await File(partialPath).rename(videoPath);
      } on FileSystemException catch (error) {
        AppLogger.warning(
          'shot library video color',
          'swap failed : keep original',
          error: error.message,
        );
        await _deleteQuietly(partialPath);
        return _index;
      }
      return _replaceIndex(
        _index.withShotReplaced(await _rewriteThumbnailFromVideo(shot)),
      );
    });
  }

  @override
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds) => _runInOrder(
    () => _replaceIndex(_index.withShotsTrashed(shotIds, _readNow())),
  );

  @override
  Future<ShotLibraryIndex> restoreShots(Set<String> shotIds) =>
      _runInOrder(() => _replaceIndex(_index.withShotsRestored(shotIds)));

  @override
  Future<ShotLibraryIndex> purgeShots(Set<String> shotIds) =>
      _runInOrder(() => _purge(shotIds));

  /// 완전히 지우기: 색인에서 먼저 제거 > 색인 원문에 흔적이 없는 샷의 파일만 삭제 (최근 삭제에 있는 샷만)
  Future<ShotLibraryIndex> _purge(Set<String> shotIds) async {
    final List<Shot> purgedShots = <Shot>[
      for (final TrashedShot trashed in _index.trashedShots)
        if (shotIds.contains(trashed.shot.id)) trashed.shot,
    ];
    if (purgedShots.isEmpty) return _index;
    final ShotLibraryIndex nextIndex = _index.withoutTrashed(shotIds);
    // 남을 색인 원문 (읽지 못한 항목 포함): id 나 영상 경로가 남아 있으면 파일 보존
    final String indexText = jsonEncode(nextIndex.toJson());
    final List<Shot> removableShots = <Shot>[
      for (final Shot shot in purgedShots)
        if (!indexText.contains(shot.id) &&
            !indexText.contains(shot.videoRelativePath))
          shot,
    ];
    // 저장 공간이 없어도 비워지게: 영상은 색인을 바꾼 뒤에만 삭제
    await _indexFile!.writeFreeingSpace(
      nextIndex,
      freeMore: () => _fileRemover.deleteSpareFiles(removableShots),
    );
    _index = nextIndex;
    for (final Shot shot in removableShots) {
      await _fileRemover.deleteShotFiles(shot);
    }
    return nextIndex;
  }

  /// 만료 정리: 만료 표시 맞추기 > 앞선 날에 만료를 본 샷 완전히 지우기 (기록 실패면 다음 실행에 다시)
  Future<void> _sweepExpiredShots() async {
    if (_index.trashedShots.isEmpty) return;
    final DateTime now = _readNow();
    final Set<String> purgeableIds = <String>{
      for (final TrashedShot trashed in _index.trashedShots)
        if (trashed.canPurge(now)) trashed.shot.id,
    };
    final List<TrashedShot> marked = <TrashedShot>[
      for (final TrashedShot trashed in _index.trashedShots)
        trashed.markExpiry(now),
    ];
    try {
      if (!listEquals(marked, _index.trashedShots)) {
        await _replaceIndex(_index.withTrashedReplaced(marked));
      }
      await _purge(purgeableIds);
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library trash',
        'expiry sweep failed',
        error: error.message,
      );
    }
  }

  @override
  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style) {
    return _runInOrder(() => _replaceIndex(_index.withDefaultStyle(style)));
  }

  @override
  Future<void> saveAnalysisJudgement(
    String shotId,
    Map<String, Object?> judgementJson,
  ) => _runInOrder(
    () => ShotAnalysisJudgementFile.write(
      _analysisJudgementFileOf(shotId),
      judgementJson,
    ),
  );

  @override
  Future<Map<String, Object?>?> loadAnalysisJudgement(String shotId) =>
      _runInOrder(
        () => ShotAnalysisJudgementFile.read(_analysisJudgementFileOf(shotId)),
      );

  /// 앞선 작업이 끝난 뒤 실행 (앞선 작업의 실패는 이어받지 않음)
  Future<T> _runInOrder<T>(Future<T> Function() operation) {
    final Future<T> operationResult = _lastOperation.then((_) async {
      await _ensureLoaded();
      return operation();
    });
    _lastOperation = operationResult.then<void>((_) {}, onError: (_) {});
    return operationResult;
  }

  /// 첫 작업 전 1회: 저장 폴더 준비 > 색인 읽기 > 색인에 없는 샷 파일 정리 > 끊긴 영상 교체 복구 > 만료된 최근 삭제 정리 > 빈·다른 장면 미리보기 보충
  Future<void> _ensureLoaded() async {
    if (_indexFile != null) return;
    final Directory documentsDirectory = await _resolveDocumentsDirectory();
    final Directory shotsDirectory = Directory(
      '${documentsDirectory.path}/$shotsDirectoryName',
    );
    await shotsDirectory.create(recursive: true);
    await ShotFileRemover.deletePartialFiles(shotsDirectory, partialFileSuffix);
    final ShotIndexFile indexFile = ShotIndexFile(
      '${shotsDirectory.path}/$indexFileName',
      readNow: _readNow,
    );
    _index = await indexFile.read();
    await ShotOrphanFiles.delete(shotsDirectory, indexFile);
    _storageRootPath = documentsDirectory.path;
    await ShotHdrSwapRecovery.restore(<String>[
      for (final Shot shot in _index.shots)
        _toAbsolutePath(shot.videoRelativePath),
      for (final TrashedShot trashed in _index.trashedShots)
        _toAbsolutePath(trashed.shot.videoRelativePath),
    ]);
    _indexFile = indexFile;
    await _sweepExpiredShots();
    final ShotLibraryIndex filledIndex = await _thumbnailWriter.refreshStale(
      _index,
      toThumbnailRelativePath: _thumbnailRelativePath,
      toAbsolutePath: _toAbsolutePath,
    );
    if (identical(filledIndex, _index)) return;
    // 기록 실패 허용 (보관함은 열리고 다음 실행에 다시 보충)
    try {
      await _replaceIndex(filledIndex);
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library thumbnail',
        'index write failed',
        error: error.message,
      );
    }
  }

  // 미리보기: 기본 장면 shots/{id}.jpg, 다른 장면 shots/{id}_f{밀리초}.jpg (이름이 달라야 그림 캐시가 옛 사진을 쓰지 않음)
  String _thumbnailRelativePath(String shotId, Duration? frameTime) {
    final String frameSuffix = frameTime == null
        ? ''
        : '_f${frameTime.inMilliseconds}';
    return '$shotsDirectoryName/$shotId$frameSuffix.$thumbnailFileExtension';
  }

  Future<Shot> _refreshThumbnail(Shot shot) => _thumbnailWriter.refreshShot(
    shot,
    toThumbnailRelativePath: _thumbnailRelativePath,
    toAbsolutePath: _toAbsolutePath,
  );

  /// 영상이 바뀐 샷의 사진을 새 이름으로 다시 뽑아 교체 (그림 캐시가 옛 사진을 쓰지 않게 이름에 시각 포함, 실패면 받은 샷 그대로)
  Future<Shot> _rewriteThumbnailFromVideo(Shot shot) async {
    final Duration? desiredFrameTime = ShotThumbnailFrame.desiredTimeOf(
      shot.content,
    );
    final String nextRelativePath =
        '$shotsDirectoryName/${shot.id}_c${_readNow().millisecondsSinceEpoch}.$thumbnailFileExtension';
    final bool hasThumbnail = await _thumbnailWriter.write(
      videoPath: _toAbsolutePath(shot.videoRelativePath),
      thumbnailPath: _toAbsolutePath(nextRelativePath),
      frameTime: desiredFrameTime ?? ShotThumbnailFrame.defaultTime,
    );
    if (!hasThumbnail) return shot;
    final String? oldRelativePath = shot.thumbnailRelativePath;
    if (oldRelativePath != null) {
      await _deleteQuietly(_toAbsolutePath(oldRelativePath));
    }
    return shot.withThumbnail(
      relativePath: nextRelativePath,
      frameTime: desiredFrameTime,
    );
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      AppLogger.warning(
        'shot library delete',
        'leftover delete failed',
        error: error,
      );
    }
  }

  /// 색인 파일 교체 성공 후에만 메모리 색인 갱신
  Future<ShotLibraryIndex> _replaceIndex(ShotLibraryIndex nextIndex) async {
    await _indexFile!.write(nextIndex);
    return _index = nextIndex;
  }

  Shot _requireShot(String shotId) {
    final Shot? shot = _index.findShot(shotId);
    if (shot == null) throw StateError('shot not found : $shotId');
    return shot;
  }

  Future<ShotVideoInfo?> _readVideoInfoOrNull(String videoPath) async {
    final ShotVideoInfoReader? videoInfoReader = _videoInfoReader;
    if (videoInfoReader == null) return null;
    try {
      return await videoInfoReader.readVideoInfo(videoPath);
    } catch (error) {
      AppLogger.warning(
        'shot library video info',
        'read failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return null;
    }
  }

  // 분석 판단값: shots/{id}.analysis.json
  File _analysisJudgementFileOf(String shotId) => File(
    _toAbsolutePath(
      '$shotsDirectoryName/${ShotAnalysisJudgementFile.fileNameFor(shotId)}',
    ),
  );

  ShotFileRemover get _fileRemover => ShotFileRemover(
    toAbsolutePath: _toAbsolutePath,
    analysisJudgementFileOf: _analysisJudgementFileOf,
  );

  String _toAbsolutePath(String relativePath) =>
      '$_storageRootPath/$relativePath';

  /// HDR 영상은 SDR 사본으로, 그 외는 그대로 복사 (변환 실패도 원본 복사)
  Future<void> _storeVideoAtomically(
    String sourceVideoPath,
    String destinationPath,
  ) async {
    final ShotVideoColorConverter? colorConverter = _videoColorConverter;
    if (colorConverter != null) {
      final String partialPath = '$destinationPath$partialFileSuffix';
      final bool isConverted = await colorConverter.convertToSdr(
        sourcePath: sourceVideoPath,
        outputPath: partialPath,
      );
      if (isConverted && await File(partialPath).exists()) {
        await File(partialPath).rename(destinationPath);
        return;
      }
      await _deleteQuietly(partialPath);
    }
    await _copyVideoAtomically(sourceVideoPath, destinationPath);
  }

  /// 임시 이름(.part)으로 복사 후 이름 변경: 앱이 중간에 꺼져도 반쪽 영상이 샷 이름으로 남지 않음 (실패 시 .part 삭제)
  Future<void> _copyVideoAtomically(
    String sourceVideoPath,
    String destinationPath,
  ) async {
    final String partialPath = '$destinationPath$partialFileSuffix';
    try {
      await File(sourceVideoPath).copy(partialPath);
      await File(partialPath).rename(destinationPath);
    } catch (_) {
      await _deleteQuietly(partialPath);
      rethrow;
    }
  }

  /// 예: shot_1764650000000000_3fa9
  String _createShotId(DateTime now) {
    final String randomSuffix = _random
        .nextInt(_shotIdRandomRange)
        .toRadixString(16)
        .padLeft(4, '0');
    return '${_shotIdPrefix}_${now.microsecondsSinceEpoch}_$randomSuffix';
  }

  /// 원본 경로 > 소문자 확장자 (영숫자 5자 이내가 아니면 mp4)
  String _readVideoFileExtension(String sourceVideoPath) {
    final String fileName = sourceVideoPath.split(RegExp(r'[/\\]')).last;
    final int dotPosition = fileName.lastIndexOf('.');
    if (dotPosition <= 0) return fallbackVideoFileExtension;
    final String extension = fileName.substring(dotPosition + 1).toLowerCase();
    final bool isSafeExtension =
        extension.isNotEmpty &&
        extension.length <= _maximumVideoFileExtensionLength &&
        RegExp(r'^[a-z0-9]+$').hasMatch(extension);
    return isSafeExtension ? extension : fallbackVideoFileExtension;
  }
}
