import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/presentation/save_ad_break.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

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
    // 저장 길이·카드 장면 시각 계산에 쓰는 지금 요청
    VideoExportRequest readRequest() => _buildClip(
      ref,
      sourceVideoPath: sourceVideoPath,
      videoAspectRatio: videoAspectRatio,
      sourceVideo: sourceVideo,
      content: readContent(),
      isExportMirrored: mirrorChoice?.value,
      isOverlayMotionEnabled: !BsMotion.isReduced(context),
    ).$1;
    await showEditorExportSheet(
      context,
      ref,
      sourceVideoBytes: _toKeptBytes(sourceVideo, initialContent),
      sourceShortSidePixels: sourceVideo.shortSidePixels,
      mirrorChoice: mirrorChoice,
      lineColor: initialContent.style.color,
      readSavedDuration: () =>
          ref.read(videoExportServiceProvider).toSavedDuration(readRequest()),
      readCardFrameTime: () =>
          ref.read(videoExportServiceProvider).toCardFrameTime(readRequest()),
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
int _toKeptBytes(ExportSourceVideoInfo sourceVideo, ShotContent content) {
  final ShotTrimRange? trim = content
      .withResolvedTrim(sourceVideo.duration)
      .trim;
  return trim == null
      ? sourceVideo.fileBytes
      : (sourceVideo.fileBytes * trim.toKeptFraction(sourceVideo.duration))
            .round();
}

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
  final (
    VideoExportRequest request,
    OverlayFrameRasterizer rasterizer,
  ) = _buildClip(
    ref,
    sourceVideoPath: sourceVideoPath,
    videoAspectRatio: videoAspectRatio,
    sourceVideo: sourceVideo,
    content: content,
    isExportMirrored: isExportMirrored,
    isOverlayMotionEnabled: isOverlayMotionEnabled,
  );
  unawaited(
    ref
        .read(videoExportProvider.notifier)
        .start(request, rasterizer, deliveryGate: deliveryGate),
  );
}

/// 타구 하나의 내보내기 요청과 겹침 그림 (옵션은 저장을 누른 시점 값)
(VideoExportRequest, OverlayFrameRasterizer) _buildClip(
  WidgetRef ref, {
  required String sourceVideoPath,
  required double videoAspectRatio,
  required ExportSourceVideoInfo sourceVideo,
  required ShotContent content,
  required bool? isExportMirrored,
  required bool isOverlayMotionEnabled,
}) {
  final VideoExportOptions options = ref.read(
    effectiveVideoExportOptionsProvider,
  );
  return (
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
      // 저장된 자동 구간은 옛 타구의 것일 수 있어 내보내기 직전에 다시 계산
      trim: content.withResolvedTrim(sourceVideo.duration).trim,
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
  );
}

/// 여러 타구를 한 영상으로: 영상 정보 읽기 > 저장 시트 > PRO 확인 > 타구별 합성 > 순서대로 이어 붙임
/// 영상 하나라도 못 읽으면 시트를 열지 않고 false
Future<bool> showShotJoinExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<Shot> shots,
  required String? Function(Shot shot) resolveVideoFilePath,
}) async {
  final List<String> videoFilePaths = <String>[
    for (final Shot shot in shots) ?resolveVideoFilePath(shot),
  ];
  if (videoFilePaths.length != shots.length) return false;
  final List<ExportSourceVideoInfo> sources = <ExportSourceVideoInfo>[];
  try {
    for (final String videoFilePath in videoFilePaths) {
      sources.add(
        await ref.read(exportSourceVideoReaderProvider).read(videoFilePath),
      );
    }
  } catch (error) {
    AppLogger.error('library video join', 'source read failed', error: error);
    return false;
  }
  if (!context.mounted) return true;
  final bool isMotionEnabled = !BsMotion.isReduced(context);
  // 저장 길이 계산과 내보내기가 같은 요청 목록을 씀
  List<(VideoExportRequest, OverlayFrameRasterizer)> buildClips() =>
      <(VideoExportRequest, OverlayFrameRasterizer)>[
        for (final (int index, Shot shot) in shots.indexed)
          _buildClip(
            ref,
            sourceVideoPath: videoFilePaths[index],
            videoAspectRatio: shot.videoAspectRatio,
            sourceVideo: sources[index],
            content: shot.content,
            isExportMirrored: null,
            isOverlayMotionEnabled: isMotionEnabled,
          ),
      ];
  await showEditorExportSheet(
    context,
    ref,
    title: AppLocalizations.of(context).editorJoinShots(shots.length),
    isProRequired: true,
    lineColor: shots.first.content.style.color,
    sourceVideoBytes: <int>[
      for (final (int index, Shot shot) in shots.indexed)
        _toKeptBytes(sources[index], shot.content),
    ].fold(0, (int total, int bytes) => total + bytes),
    sourceShortSidePixels: sources.first.shortSidePixels,
    readSavedDuration: () => <Duration>[
      for (final (VideoExportRequest request, _) in buildClips())
        ref.read(videoExportServiceProvider).toSavedDuration(request),
    ].fold(Duration.zero, (Duration total, Duration clip) => total + clip),
    readCardFrameTime: () => ref
        .read(videoExportServiceProvider)
        .toJoinedCardFrameTime(<VideoExportRequest>[
          for (final (VideoExportRequest request, _) in buildClips()) request,
        ]),
    onSavePressed: () => unawaited(
      ref.read(videoExportProvider.notifier).startJoined(buildClips()),
    ),
  );
  return true;
}
