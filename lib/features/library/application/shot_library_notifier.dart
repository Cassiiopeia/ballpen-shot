import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/file_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/native_shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/application/shot_video_color_converter.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/library/application/shot_library_failure.dart';

/// 저장·보관함 사용 가능 여부: 웹은 파일 저장 불가
final isShotLibrarySupportedProvider = Provider<bool>((Ref ref) => !kIsWeb);

/// 기본 샷 저장소: 웹은 메모리, 앱은 파일 + 저장 때 영상 정보 읽기 (개발자 도구 덮개가 같은 저장소를 감쌀 때도 씀)
ShotRepository createDefaultShotRepository(Ref ref) {
  if (kIsWeb) return MemoryShotRepository();
  return FileShotRepository(
    resolveDocumentsDirectory: getApplicationDocumentsDirectory,
    thumbnailExtractor: const NativeShotThumbnailExtractor(),
    videoColorConverter: const NativeShotVideoColorConverter(),
    videoInfoReader: ref.watch(shotVideoInfoReaderProvider),
  );
}

final shotRepositoryProvider = Provider<ShotRepository>(
  createDefaultShotRepository,
);

final shotLibraryProvider =
    AsyncNotifierProvider<ShotLibraryNotifier, ShotLibraryState>(
      ShotLibraryNotifier.new,
      // 자동 재시도 끔: 읽기 실패를 바로 알리고 다시 시도는 시작 화면 버튼으로
      retry: (int retryCount, Object error) => null,
    );

/// 보관함 상태 변경: 샷 저장·갱신, 즐겨찾기, 삭제·되살리기·완전 삭제, 기본 스타일
class ShotLibraryNotifier extends AsyncNotifier<ShotLibraryState> {
  static const ShotLibraryService _libraryService = ShotLibraryService();

  ShotRepository get _repository => ref.read(shotRepositoryProvider);

  @override
  Future<ShotLibraryState> build() async {
    final ShotRepository repository = ref.watch(shotRepositoryProvider);
    final ShotLibraryIndex index = await repository.loadIndex();
    if (index.isRecovered) {
      // 읽는 중에는 다른 상태를 바꿀 수 없어 한 박자 뒤
      Future<void>.microtask(() {
        if (ref.mounted) {
          ref.read(libraryNoticeProvider.notifier).showIndexRecovered();
        }
      });
    }
    return _toState(repository, index);
  }

  /// 완료: shotId가 있으면 그 샷 갱신, 없으면 새 샷 > 저장한 샷 id (실패 시 예외 전달)
  Future<String> saveShot({
    required String? shotId,
    required String? sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
  }) async {
    if (shotId != null) {
      _applyIndex(
        await _repository.updateShot(
          shotId,
          (Shot latestShot, DateTime now) =>
              latestShot.withUserEdit(content, now),
        ),
      );
      return shotId;
    }
    if (sourceVideoPath == null) {
      throw StateError('new shot needs a source video path');
    }
    final ShotLibraryIndex createdIndex = await _repository.createShot(
      sourceVideoPath: sourceVideoPath,
      videoAspectRatio: videoAspectRatio,
      content: content,
    );
    _applyIndex(createdIndex);
    return createdIndex.shots.last.id;
  }

  /// 분석할 새 샷 만들기(분석을 시작하면 하루 분석 수에 셈) > 만든 샷 (실패 시 사유를 기록하고 null)
  /// 분석 기록: 바로 분석이면 pending, isWaitingForStart면 없이 고른 구간만 남김 (대기열·재예약 대상 아님, #1120)
  Future<Shot?> createAnalyzingShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    AnalysisRange? analysisRange,
    bool isWaitingForStart = false,
  }) async {
    Shot? createdShot;
    await _applyChange('create', () async {
      final ShotLibraryIndex index = await _repository.createShot(
        sourceVideoPath: sourceVideoPath,
        videoAspectRatio: videoAspectRatio,
        content: content,
        analysis: isWaitingForStart
            ? null
            : ShotAnalysis(
                status: ShotAnalysisStatus.pending,
                analysisRange: analysisRange,
              ),
        clearedAnalysisRange: isWaitingForStart ? analysisRange : null,
        isDailyAnalysisUncounted: true,
      );
      createdShot = index.shots.last;
      return index;
    });
    return createdShot;
  }

  /// 샷 하나 갱신: 저장소가 최신 샷에 change 적용 (실패 시 사유만 기록)
  Future<void> updateShot(
    String changeName,
    String shotId,
    ShotChange change,
  ) => _applyChange(changeName, () => _repository.updateShot(shotId, change));

  /// 여러 샷을 한 번에 갱신 > 갱신한 샷 id (저장 실패면 빈 집합, 그새 없어진 샷은 빠짐)
  Future<Set<String>> updateShots(
    String changeName,
    Set<String> shotIds,
    ShotChange change,
  ) async {
    Set<String> updatedShotIds = const <String>{};
    await _applyChange(changeName, () async {
      final ShotLibraryIndex index = await _repository.updateShots(
        shotIds,
        change,
      );
      updatedShotIds = <String>{
        for (final Shot shot in index.shots)
          if (shotIds.contains(shot.id)) shot.id,
      };
      return index;
    });
    return updatedShotIds;
  }

  /// 갤러리에 저장한 시각 기록 (수정 시각·정렬은 그대로)
  Future<void> markGallerySaved(String shotId) => updateShots(
    'gallery saved',
    <String>{shotId},
    (Shot latestShot, DateTime now) => latestShot.copyWith(gallerySavedAt: now),
  );

  /// 영상 정보: 저장된 값 그대로, 없으면(이전 저장분) 영상 사본에서 한 번 읽어 기록 (읽지 못하면 null)
  Future<ShotVideoInfo?> fillMissingVideoInfo(String shotId) async {
    final ShotLibraryState? library = state.value;
    final Shot? shot = library?.findShot(shotId);
    if (library == null || shot == null) return null;
    final ShotVideoInfo? savedVideoInfo = shot.videoInfo;
    if (savedVideoInfo != null) return savedVideoInfo;
    // 파일이 없는 저장소는 기록된 경로 그대로
    final String videoFilePath =
        library.resolveFilePath(shot.videoRelativePath) ??
        shot.videoRelativePath;
    final ShotVideoInfoReader? videoInfoReader = ref.read(
      shotVideoInfoReaderProvider,
    );
    if (videoInfoReader == null) return null;
    final ShotVideoInfo videoInfo;
    try {
      videoInfo = await videoInfoReader.readVideoInfo(videoFilePath);
    } catch (error) {
      AppLogger.warning(
        'shot library video info',
        'fill failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return null;
    }
    await updateShot(
      'video info',
      shotId,
      (Shot latestShot, _) => latestShot.copyWith(videoInfo: videoInfo),
    );
    return videoInfo;
  }

  /// 샷 열기 직전: 예전 HDR 영상이면 SDR 사본으로 교체 (원본 보존, 실패해도 열기는 계속)
  Future<void> convertStoredVideoToSdrIfHdr(String shotId) async {
    try {
      final ShotLibraryIndex nextIndex = await _repository
          .convertStoredVideoToSdrIfHdr(shotId);
      state = AsyncData<ShotLibraryState>(_toState(_repository, nextIndex));
    } catch (error) {
      AppLogger.warning(
        'shot library video color',
        'lazy convert failed : keep original reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  Future<void> toggleFavorite(String shotId) async {
    final bool isFavorite = state.value?.findShot(shotId)?.isFavorite ?? false;
    await _applyChange(
      'favorite',
      () => _repository.setFavorite(shotId, isFavorite: !isFavorite),
    );
    _notifyIfSaveFailed('favorite', shotId);
  }

  /// 여러 샷의 즐겨찾기를 한 값으로 (보관함 선택 모드)
  Future<void> setFavorite(
    Set<String> shotIds, {
    required bool isFavorite,
  }) async {
    if (shotIds.isEmpty) return;
    await _applyChange('favorite', () async {
      ShotLibraryIndex? latestIndex;
      for (final String shotId in shotIds) {
        latestIndex = await _repository.setFavorite(
          shotId,
          isFavorite: isFavorite,
        );
      }
      return latestIndex!;
    });
    _notifyIfSaveFailed('favorite', shotIds.first);
  }

  Future<void> deleteShots(Set<String> shotIds) async {
    if (shotIds.isEmpty) return;
    await _applyChange('delete', () => _repository.deleteShots(shotIds));
    if (ref.mounted && state.value?.lastFailure?.changeName == 'delete') {
      ref.read(libraryNoticeProvider.notifier).showDeleteFailed(shotIds.first);
    }
  }

  /// 최근 삭제 > 보관함으로
  Future<void> restoreShots(Set<String> shotIds) async {
    await _applyChange('restore', () => _repository.restoreShots(shotIds));
    _notifyIfSaveFailed('restore', '');
  }

  /// 최근 삭제에서 완전히 지움 (되돌릴 수 없음)
  Future<void> purgeShots(Set<String> shotIds) async {
    if (shotIds.isEmpty) return;
    await _applyChange('purge', () => _repository.purgeShots(shotIds));
    if (ref.mounted && state.value?.lastFailure?.changeName == 'purge') {
      ref.read(libraryNoticeProvider.notifier).showDeleteFailed('');
    }
  }

  /// 최근 삭제 비우기
  Future<void> emptyTrash() => purgeShots(<String>{
    for (final TrashedShot trashed
        in state.value?.trashedShots ?? const <TrashedShot>[])
      trashed.shot.id,
  });

  Future<void> saveDefaultStyle(TrajectoryStyle style) async {
    if (state.value?.defaultStyle == style) return;
    await _applyChange(
      'default style',
      () => _repository.saveDefaultStyle(style),
    );
    // 샷 칸 강조 없음
    _notifyIfSaveFailed('default style', '');
  }

  /// 방금 한 변경이 실패했으면 한 줄 안내
  void _notifyIfSaveFailed(String changeName, String shotId) {
    if (!ref.mounted || state.value?.lastFailure?.changeName != changeName) {
      return;
    }
    ref.read(libraryNoticeProvider.notifier).showChangeFailed(shotId);
  }

  /// 저장소 변경 > 상태 반영 (실패 시 목록은 유지하고 사유만 상태에 기록)
  Future<void> _applyChange(
    String changeName,
    Future<ShotLibraryIndex> Function() change,
  ) async {
    try {
      _applyIndex(await change());
      AppLogger.info('shot library $changeName', 'done');
    } catch (error) {
      final FailureReason reason = FailureReasonClassifier.classify(error);
      AppLogger.error(
        'shot library $changeName',
        'failed : reason=${reason.name}',
        error: error,
      );
      _recordFailure(changeName, reason);
    }
  }

  void _recordFailure(String changeName, FailureReason reason) {
    final ShotLibraryState? current = state.value;
    if (current == null || !ref.mounted) return;
    state = AsyncData<ShotLibraryState>(
      current.withFailure(
        ShotLibraryFailure(changeName: changeName, reason: reason),
      ),
    );
  }

  void _applyIndex(ShotLibraryIndex index) {
    if (!ref.mounted) return;
    state = AsyncData<ShotLibraryState>(_toState(_repository, index));
  }

  ShotLibraryState _toState(ShotRepository repository, ShotLibraryIndex index) {
    return ShotLibraryState(
      shots: _libraryService.sortNewestFirst(index.shots),
      trashedShots: index.trashedShots.reversed.toList(),
      defaultStyle: index.defaultStyle,
      storageRootPath: repository.storageRootPath,
    );
  }
}
