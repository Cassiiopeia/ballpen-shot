import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/pro_save_content.dart';
import 'package:ballpen_shot/features/review/application/review_prompt_coordinator.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/presentation/save_ad_break.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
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
  // 하나라도 저장되면 저장 한 번으로 셈 (시트를 먼저 닫아도, 광고 판정·복귀 광고·별점 요청 기준)
  final ReviewPromptCoordinator reviewPrompt = ref.read(
    reviewPromptCoordinatorProvider,
  );
  bool isSaveCounted = false;
  void countSaveOnce() {
    if (isSaveCounted) return;
    isSaveCounted = true;
    unawaited(adCoordinator.noteSaveCompleted());
    unawaited(reviewPrompt.recordSaveSucceeded());
  }

  // 저장을 누른 시점의 옵션으로 만든 묶음
  List<VideoExportBatchItem> buildItems() => <VideoExportBatchItem>[
    for (final (int index, Shot shot) in shots.indexed)
      _buildItem(
        ref,
        shot: shot,
        sourceVideoPath: sources.videoFilePaths[index],
        sourceVideo: sources.videos[index],
        isOverlayMotionEnabled: isMotionEnabled,
        onSaved: countSaveOnce,
      ),
  ];
  // 저장할 선이 없는 샷은 시작 전에 빼고 결과에 알림
  void startBatch() {
    final VideoExportService service = ref.read(videoExportServiceProvider);
    final List<VideoExportBatchItem> items = buildItems();
    final List<VideoExportBatchItem> savable = <VideoExportBatchItem>[
      for (final VideoExportBatchItem batchItem in items)
        if (service.hasSomethingToSave(batchItem.request)) batchItem,
    ];
    unawaited(
      ref
          .read(videoExportBatchProvider.notifier)
          .start(
            savable,
            excludedCount: items.length - savable.length,
            deliveryGate: savable.isEmpty ? null : runSaveAdBreak(context, ref),
          ),
    );
  }

  final AppLocalizations texts = AppLocalizations.of(context);
  try {
    await showEditorExportSheet(
      context,
      ref,
      title: texts.editorResaveTitle(shots.length),
      isBatch: true,
      savedVideoNote: shots.any((Shot shot) => shot.gallerySavedAt != null)
          ? texts.libraryResaveNote
          : null,
      sourceVideoBytes: 0,
      sourceShortSidePixels: sources.videos.first.shortSidePixels,
      readSavedDuration: null,
      readSceneRequest: () {
        final VideoExportBatchState batch = ref.read(videoExportBatchProvider);
        return batch.items[batch.queue[batch.position]].request;
      },
      readProItems: () => <ProSaveItem>{
        for (final Shot shot in shots)
          ...findProSaveItems(
            shot.content,
            ref.read(videoExportOptionsProvider),
            ref.read(featureAccessProvider),
          ),
      },
      onSavePressed: startBatch,
    );
  } finally {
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
  required void Function() onSaved,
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
  final void Function() recordGallerySave = toGallerySaveRecorder(ref, shot.id);
  return (
    request: request,
    rasterizer: rasterizer,
    onSavedToGallery: () {
      recordGallerySave();
      onSaved();
    },
  );
}
