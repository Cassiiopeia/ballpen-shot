import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/settings/application/app_storage_scanner.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';

/// 저장 공간: 보관함 영상(사본 + 미리보기 + HDR 보존 원본), 최근 삭제, 임시 파일
@immutable
class AppStorageUsage {
  const AppStorageUsage({
    this.libraryBytes = 0,
    this.trashBytes = 0,
    this.temporaryBytes = 0,
  });

  final int libraryBytes;
  // 최근 삭제에 남아 있는 영상
  final int trashBytes;
  final int temporaryBytes;

  int get totalBytes => libraryBytes + trashBytes + temporaryBytes;
}

final appStorageScannerProvider = Provider<AppStorageScanner>(
  (Ref ref) => FileAppStorageScanner(),
);

/// 설정 화면을 열 때와 샷 목록이 바뀔 때 다시 잼
final appStorageUsageProvider = FutureProvider.autoDispose<AppStorageUsage>((
  Ref ref,
) async {
  final ShotLibraryState? library = ref.watch(shotLibraryProvider).value;
  final AppStorageScanner scanner = ref.watch(appStorageScannerProvider);
  List<String> toFilePaths(Iterable<Shot> shots) => <String>[
    for (final Shot shot in shots) ...<String>[
      ?library?.resolveFilePath(shot.videoRelativePath),
      // 예전 HDR 샷의 보존 원본 (없으면 0)
      ?library?.resolveFilePath(shot.hdrOriginalRelativePath),
      ?library?.resolveFilePath(shot.thumbnailRelativePath),
    ],
  ];
  final List<String> libraryFilePaths = toFilePaths(
    library?.shots ?? const <Shot>[],
  );
  final List<String> trashFilePaths = toFilePaths(<Shot>[
    for (final TrashedShot trashed
        in library?.trashedShots ?? const <TrashedShot>[])
      trashed.shot,
  ]);
  try {
    return AppStorageUsage(
      libraryBytes: await scanner.measureFiles(libraryFilePaths),
      trashBytes: await scanner.measureFiles(trashFilePaths),
      temporaryBytes: await scanner.measureTemporaryFiles(),
    );
  } catch (error) {
    AppLogger.warning(
      'app storage',
      'measure failed : reason=${FailureReasonClassifier.classify(error).name}',
      error: error,
    );
    rethrow;
  }
});

/// 지금 임시 파일을 지워도 되는지: 영상 가져오는 중, 분석 중·대기, 샷 없는 분석(영상이 임시 폴더), 영상 만드는 중·저장·공유에 넘긴 중이면 안 됨
final canClearTemporaryFilesProvider = Provider.autoDispose<bool>((Ref ref) {
  final bool isTemporaryVideoInUse = ref
      .watch(analysisQueueProvider)
      .any((AnalysisJob job) => job.isActive || job.shotId == null);
  return !isTemporaryVideoInUse &&
      !ref.watch(videoImportProvider).isRunning &&
      !ref.watch(videoExportProvider).isRunning &&
      !ref.watch(isExportDeliveryPendingProvider);
});
