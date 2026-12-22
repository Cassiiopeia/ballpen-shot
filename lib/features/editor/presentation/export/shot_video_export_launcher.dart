import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/presentation/save_ad_break.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 샷 영상 저장 시트 열기 (편집 화면·보관함 공통): 옵션 시트 > 저장 > 그 시점의 편집 내용·옵션으로 내보내기 시작
/// readContent는 저장을 누를 때 읽음 (편집 화면은 지금 편집 중인 내용, 보관함은 저장된 내용)
/// canChooseMirror: 편집 화면에서만 이번 출력의 방향을 선택
Future<void> showShotVideoExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required String sourceVideoPath,
  required double videoAspectRatio,
  required ExportSourceVideoInfo sourceVideo,
  required ShotContent Function() readContent,
  bool canChooseMirror = false,
}) async {
  // 다시 시도할 때도 같은 방향을 쓰고 시트를 닫으면 선택을 버림
  final ShotContent initialContent = readContent();
  final ValueNotifier<bool>? mirrorChoice = canChooseMirror
      ? ValueNotifier<bool>(initialContent.isMirrored)
      : null;
  final AdCoordinator adCoordinator = ref.read(adCoordinatorProvider.notifier);
  unawaited(adCoordinator.warmUp());
  // 시트가 열린 동안 끝까지 만든 저장만 셈 (광고 판정·복귀 광고 기준)
  final ProviderSubscription<VideoExportStatus> completionWatch = ref
      .listenManual(
        videoExportProvider.select((VideoExportState s) => s.status),
        (_, VideoExportStatus status) {
          if (status == VideoExportStatus.completed) {
            unawaited(adCoordinator.noteSaveCompleted());
          }
        },
      );
  try {
    await showEditorExportSheet(
      context,
      ref,
      sourceVideoBytes: _toKeptBytes(sourceVideo, initialContent.trim),
      sourceShortSidePixels: sourceVideo.shortSidePixels,
      mirrorChoice: mirrorChoice,
      onSavePressed: () => _startExport(
        ref,
        // 저장은 바로 시작하고 광고는 그 위에서 진행
        deliveryGate: runSaveAdBreak(context, ref),
        sourceVideoPath: sourceVideoPath,
        videoAspectRatio: videoAspectRatio,
        sourceVideo: sourceVideo,
        content: readContent(),
        isExportMirrored: mirrorChoice?.value,
        isOverlayMotionEnabled: !BsMotion.isReduced(context),
      ),
    );
  } finally {
    completionWatch.close();
    // 편집 화면·보관함으로 돌아온 뒤 동의·추적 허용·광고 받기 시작
    unawaited(adCoordinator.warmUp());
    mirrorChoice?.dispose();
  }
}

/// 예상 크기의 기준: 자른 구간이 있으면 원본 크기 x 남는 비율
int _toKeptBytes(ExportSourceVideoInfo sourceVideo, ShotTrimRange? trim) =>
    trim == null
    ? sourceVideo.fileBytes
    : (sourceVideo.fileBytes * trim.toKeptFraction(sourceVideo.duration))
          .round();

/// 편집 내용·옵션 고정 > 내보내기 시작 (원본 영상은 수정하지 않음, 끝을 기다리지 않음)
void _startExport(
  WidgetRef ref, {
  required String sourceVideoPath,
  required double videoAspectRatio,
  required ExportSourceVideoInfo sourceVideo,
  required ShotContent content,
  required bool? isExportMirrored,
  required bool isOverlayMotionEnabled,
  required Future<void> deliveryGate,
}) {
  final VideoExportOptions options = ref.read(videoExportOptionsProvider);
  unawaited(
    ref
        .read(videoExportProvider.notifier)
        .start(
          VideoExportRequest(
            sourceVideoPath: sourceVideoPath,
            videoDuration: sourceVideo.duration,
            videoAspectRatio: videoAspectRatio,
            videoFramesPerSecond: sourceVideo.framesPerSecond,
            flights: content.flights,
            style: content.style,
            options: options,
            isMirrored: isExportMirrored ?? content.isMirrored,
            overlay: content.overlay,
            isOverlayMotionEnabled: isOverlayMotionEnabled,
            trim: content.trim,
          ),
          TrajectoryOverlayRasterizer(
            flights: content.flights,
            style: content.style,
            isFullPathVisible: options.isFullPathVisible,
            markers: content.overlay.markers,
            distanceUnit: ref.read(distanceUnitProvider),
            numbers: content.overlay.numbers,
            scorecard: content.overlay.scorecard,
            isOverlayMotionEnabled: isOverlayMotionEnabled,
          ),
          deliveryGate: deliveryGate,
        ),
  );
}
