import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/pro_save_content.dart';
import 'package:ballpen_shot/features/review/application/review_prompt_coordinator.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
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

/// 저장 성공 > 그 샷의 저장 시각 기록 (시트를 먼저 닫아도 남게 보관함 객체를 미리 잡음)
void Function() toGallerySaveRecorder(WidgetRef ref, String shotId) {
  final ShotLibraryNotifier library = ref.read(shotLibraryProvider.notifier);
  return () => unawaited(library.markGallerySaved(shotId));
}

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
  required void Function() onSavedToGallery,
  bool canChooseMirror = false,
}) async {
  // 다시 시도할 때도 같은 방향을 쓰고 시트를 닫으면 선택을 버림
  final ShotContent initialContent = readContent();
  final ValueNotifier<bool>? mirrorChoice = canChooseMirror
      ? ValueNotifier<bool>(initialContent.isMirrored)
      : null;
  final AdCoordinator adCoordinator = ref.read(adCoordinatorProvider.notifier);
  unawaited(adCoordinator.warmUp());
  final ReviewPromptCoordinator reviewPrompt = ref.read(
    reviewPromptCoordinatorProvider,
  );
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
    // 저장 길이 계산과 저장 화면의 장면에 쓰는 지금 요청
    VideoExportRequest readRequest({bool isChosenValueKept = false}) =>
        buildShotExportClip(
          ref,
          isChosenValueKept: isChosenValueKept,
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
      sourceVideoBytes: toKeptSourceBytes(sourceVideo, initialContent),
      sourceShortSidePixels: sourceVideo.shortSidePixels,
      mirrorChoice: mirrorChoice,
      readSavedDuration: () => ref
          .read(videoExportServiceProvider)
          .toSavedDuration(readRequest(isChosenValueKept: true)),
      readSceneRequest: readRequest,
      readProItems: () => findProSaveItems(
        readContent(),
        ref.read(videoExportOptionsProvider),
        ref.read(featureAccessProvider),
      ),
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
        onSavedToGallery: () {
          onSavedToGallery();
          unawaited(reviewPrompt.recordSaveSucceeded());
        },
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
int toKeptSourceBytes(ExportSourceVideoInfo sourceVideo, ShotContent content) {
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
  required void Function() onSavedToGallery,
}) {
  final (
    VideoExportRequest request,
    OverlayFrameRasterizer rasterizer,
  ) = buildShotExportClip(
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
        .start(
          request,
          rasterizer,
          deliveryGate: deliveryGate,
          onSavedToGallery: onSavedToGallery,
        ),
  );
}

/// 타구 하나의 내보내기 요청과 겹침 그림 (옵션은 저장을 누른 시점 값)
(VideoExportRequest, OverlayFrameRasterizer) buildShotExportClip(
  WidgetRef ref, {
  required String sourceVideoPath,
  required double videoAspectRatio,
  required ExportSourceVideoInfo sourceVideo,
  required ShotContent content,
  required bool? isExportMirrored,
  required bool isOverlayMotionEnabled,
  // 저장 길이 안내용: 고른 값 그대로 (영상은 만들지 않음)
  bool isChosenValueKept = false,
}) {
  // 저장·공유·이어 저장·여러 샷 저장이 모두 지나는 곳: 잠긴 값은 여기서 무료 값으로
  final FeatureAccess access = isChosenValueKept
      ? const FeatureAccess(AppTier.pro)
      : ref.read(featureAccessProvider);
  final VideoExportOptions options = toSavableOptions(
    ref.read(videoExportOptionsProvider),
    access,
  );
  final ShotContent savable = toSavableContent(content, access);
  final VideoExportRequest request = VideoExportRequest(
    sourceVideoPath: sourceVideoPath,
    videoDuration: sourceVideo.duration,
    videoAspectRatio: videoAspectRatio,
    videoFramesPerSecond: sourceVideo.framesPerSecond,
    flights: savable.flights,
    style: savable.style,
    options: options,
    isMirrored: isExportMirrored ?? savable.isMirrored,
    overlay: savable.overlay,
    isOverlayMotionEnabled: isOverlayMotionEnabled,
    // 저장된 자동 구간은 옛 타구의 것일 수 있어 내보내기 직전에 다시 계산
    trim: savable.withResolvedTrim(sourceVideo.duration).trim,
    clipEdit: savable.clipEdit,
  );
  return (
    request,
    TrajectoryOverlayRasterizer(
      flights: savable.flights,
      style: savable.style,
      isFullPathVisible: options.isFullPathVisible,
      markers: savable.overlay.markers,
      distanceUnit: ref.read(distanceUnitProvider),
      numbers: savable.overlay.numbers,
      scorecard: savable.overlay.scorecard,
      isOverlayMotionEnabled: isOverlayMotionEnabled,
      visibleArea: request.frame.area,
    ),
  );
}

/// 여러 샷의 영상 위치와 영상 정보
typedef ShotExportSources = ({
  List<String> videoFilePaths,
  List<ExportSourceVideoInfo> videos,
});

/// 샷마다 영상 위치·정보 읽기 (하나라도 못 읽으면 null)
Future<ShotExportSources?> readShotExportSources(
  WidgetRef ref, {
  required List<Shot> shots,
  required String? Function(Shot shot) resolveVideoFilePath,
}) async {
  final List<String> videoFilePaths = <String>[
    for (final Shot shot in shots) ?resolveVideoFilePath(shot),
  ];
  if (videoFilePaths.length != shots.length) return null;
  final ExportSourceVideoReader reader = ref.read(
    exportSourceVideoReaderProvider,
  );
  final List<ExportSourceVideoInfo> videos = <ExportSourceVideoInfo>[];
  try {
    for (final String videoFilePath in videoFilePaths) {
      videos.add(await reader.read(videoFilePath));
    }
  } catch (error) {
    AppLogger.error('library video sources', 'read failed', error: error);
    return null;
  }
  return (videoFilePaths: videoFilePaths, videos: videos);
}

/// 여러 타구를 한 영상으로: 영상 정보 읽기 > 저장 시트 > PRO 확인 > 타구별 합성 > 순서대로 이어 붙임
/// 영상 하나라도 못 읽으면 시트를 열지 않고 false
Future<bool> showShotJoinExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<Shot> shots,
  required String? Function(Shot shot) resolveVideoFilePath,
}) async {
  final ShotExportSources? read = await readShotExportSources(
    ref,
    shots: shots,
    resolveVideoFilePath: resolveVideoFilePath,
  );
  if (read == null) return false;
  if (!context.mounted) return true;
  final (List<String> videoFilePaths, List<ExportSourceVideoInfo> sources) = (
    read.videoFilePaths,
    read.videos,
  );
  final bool isMotionEnabled = !BsMotion.isReduced(context);
  // 저장 길이 계산과 내보내기가 같은 요청 목록을 씀
  List<(VideoExportRequest, OverlayFrameRasterizer)> buildClips() =>
      <(VideoExportRequest, OverlayFrameRasterizer)>[
        for (final (int index, Shot shot) in shots.indexed)
          buildShotExportClip(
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
    sourceVideoBytes: <int>[
      for (final (int index, Shot shot) in shots.indexed)
        toKeptSourceBytes(sources[index], shot.content),
    ].fold(0, (int total, int bytes) => total + bytes),
    sourceShortSidePixels: sources.first.shortSidePixels,
    readSavedDuration: () => <Duration>[
      for (final (VideoExportRequest request, _) in buildClips())
        ref.read(videoExportServiceProvider).toSavedDuration(request),
    ].fold(Duration.zero, (Duration total, Duration clip) => total + clip),
    readSceneRequest: () => buildClips().first.$1,
    readProItems: () => <ProSaveItem>{
      for (final Shot shot in shots)
        ...findProSaveItems(
          shot.content,
          ref.read(videoExportOptionsProvider),
          ref.read(featureAccessProvider),
        ),
    },
    onSavePressed: () => unawaited(
      ref.read(videoExportProvider.notifier).startJoined(buildClips()),
    ),
  );
  return true;
}
