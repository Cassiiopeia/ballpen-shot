import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/presentation/save_ad_break.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/presentation/export/shot_video_export_launcher.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 여러 샷을 영상 하나씩 갤러리에 저장: 영상 정보 읽기 > 저장 시트 > 차례로 저장 (광고 안내는 묶음당 한 번)
/// 영상 하나라도 못 읽으면 시트를 열지 않고 false
Future<bool> showShotBatchExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<Shot> shots,
  required String? Function(Shot shot) resolveVideoFilePath,
}) async {
  final ShotExportSources? sources = await readShotExportSources(
    ref,
    shots: shots,
    resolveVideoFilePath: resolveVideoFilePath,
  );
  if (sources == null) return false;
  if (!context.mounted) return true;
  final bool isMotionEnabled = !BsMotion.isReduced(context);
  final AdCoordinator adCoordinator = ref.read(adCoordinatorProvider.notifier);
  unawaited(adCoordinator.warmUp());
  // 하나라도 저장되면 저장 한 번으로 셈 (광고 판정·복귀 광고 기준)
  final ProviderSubscription<bool> savedWatch = ref.listenManual(
    videoExportBatchProvider.select(
      (VideoExportBatchState batch) => batch.savedCount > 0,
    ),
    (_, bool hasSaved) {
      if (hasSaved) unawaited(adCoordinator.noteSaveCompleted());
    },
  );
  // 저장을 누른 시점의 옵션으로 만든 묶음
  List<VideoExportBatchItem> buildItems() => <VideoExportBatchItem>[
    for (final (int index, Shot shot) in shots.indexed)
      _buildItem(
        ref,
        shot: shot,
        sourceVideoPath: sources.videoFilePaths[index],
        sourceVideo: sources.videos[index],
        isOverlayMotionEnabled: isMotionEnabled,
      ),
  ];
  final AppLocalizations texts = AppLocalizations.of(context);
  try {
    await showEditorExportSheet(
      context,
      ref,
      title: texts.editorResaveTitle(shots.length),
      isBatch: true,
      savedVideoNote: shots.any((Shot shot) => shot.gallerySavedAt != null)
          ? texts.librarySavedVideoNote
          : null,
      lineColor: shots.first.content.style.color,
      sourceVideoBytes: 0,
      sourceShortSidePixels: sources.videos.first.shortSidePixels,
      readSavedDuration: null,
      readCardFrameTime: () {
        final VideoExportBatchState batch = ref.read(videoExportBatchProvider);
        return ref
            .read(videoExportServiceProvider)
            .toCardFrameTime(batch.items[batch.queue[batch.position]].request);
      },
      onSavePressed: () => unawaited(
        ref
            .read(videoExportBatchProvider.notifier)
            .start(buildItems(), deliveryGate: runSaveAdBreak(context, ref)),
      ),
    );
  } finally {
    savedWatch.close();
    unawaited(adCoordinator.warmUp());
  }
  // 시트를 닫은 뒤 미뤄 둔 복귀 광고
  if (context.mounted) await adCoordinator.showReturnAdIfPending();
  return true;
}

VideoExportBatchItem _buildItem(
  WidgetRef ref, {
  required Shot shot,
  required String sourceVideoPath,
  required ExportSourceVideoInfo sourceVideo,
  required bool isOverlayMotionEnabled,
}) {
  final (
    VideoExportRequest request,
    OverlayFrameRasterizer rasterizer,
  ) = buildShotExportClip(
    ref,
    sourceVideoPath: sourceVideoPath,
    videoAspectRatio: shot.videoAspectRatio,
    sourceVideo: sourceVideo,
    content: shot.content,
    isExportMirrored: null,
    isOverlayMotionEnabled: isOverlayMotionEnabled,
  );
  return (
    request: request,
    rasterizer: rasterizer,
    onSavedToGallery: toGallerySaveRecorder(ref, shot.id),
  );
}
