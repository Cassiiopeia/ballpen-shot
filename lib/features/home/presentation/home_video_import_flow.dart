import 'dart:async';

import 'package:ballpen_shot/features/app_update/presentation/hold_new_video_for_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/home/presentation/new_video_gate.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';

/// 홈의 새 영상 가져오기: 고르기·공유 받기 > 한도·긴 영상 확인 > 샷 만들기·분석 예약 > 편집 화면
/// 가져오기 상태(여는 중, 실패, 건너뛴 수)를 가지며 저장한 샷·분석 작업 열기도 같은 openEditor 를 씀
mixin HomeVideoImportFlow<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  SwingVideoPicker get videoPicker;
  BackgroundAnalysisCoordinator get analysisCoordinator;

  /// 되돌리기 기간 중인 삭제를 지금 실행
  void commitPendingDeletion();

  EditorSession createShotSession(Shot shot);

  Future<EditorSession> createNewVideoSession(String? sourceVideoPath);

  bool isOpeningVideo = false;
  bool hasOpenFailed = false;
  // 고른 구간을 남길 샷을 저장하지 못해 가져오기를 멈춤
  bool hasRangeSaveFailed = false;
  // 마지막으로 고른 영상 중 가져오지 못해 건너뛴 수
  int skippedVideoCount = 0;

  /// 영상 고르기 버튼: 필수 업데이트 안내 확인 > 남은 분석 수 확인 > 고르기 > 가져오기
  Future<void> onPickVideoPressed() async {
    if (holdNewVideoForUpdate(ref)) return;
    if (!await confirmVideoPicking(context, ref) || !mounted) return;
    final VideoImportNotifier importNotifier = ref.read(
      videoImportProvider.notifier,
    );
    importNotifier.dismissNotice();
    return _openImportedVideo(
      openVideo: () =>
          videoPicker.pickAndOpen(onCopyStarted: importNotifier.beginPreparing),
      shouldRunNext: true,
    );
  }

  /// 공유받은 영상: 고른 영상과 같은 흐름, 분석은 대기 줄 끝 (분석 중인 묶음의 순서 유지, #332)
  Future<void> onSharedVideosReceived(List<String> videoPaths) =>
      _openImportedVideo(
        openVideo: () => videoPicker.openReceivedVideos(videoPaths),
        shouldRunNext: false,
      );

  /// 새 영상 가져오기: 선택·초기화 > 남은 분석 수 확인 > 샷 만들기·분석 예약 > 그 샷 편집 (샷을 만들 수 없으면 기본 스타일로 새 편집, 고른 구간이 있으면 저장 실패 안내 후 멈춤)
  Future<void> _openImportedVideo({
    required Future<SwingVideoPickResult> Function() openVideo,
    required bool shouldRunNext,
  }) {
    return openEditor(
      openVideo: guardNewVideo(context, ref, openVideo),
      createSession: (SwingVideoPickResult pickResult) async {
        final String? sourceVideoPath = pickResult.sourceVideoPath;
        final double? videoAspectRatio =
            pickResult.controller?.value.aspectRatio;
        // 샷 만들기 직전 재확인 (확인창이 떠 있는 동안 다른 영상이 자리를 쓸 수 있음)
        if (!mounted || !await confirmNewVideo(context, ref, sourceVideoPath)) {
          return null;
        }
        final Shot? shot = sourceVideoPath == null || videoAspectRatio == null
            ? null
            : await analysisCoordinator.importVideo(
                sourceVideoPath: sourceVideoPath,
                videoAspectRatio: videoAspectRatio,
                shouldRunNext: shouldRunNext,
                analysisRange: pickResult.analysisRange,
              );
        if (shot != null) return createShotSession(shot);
        // 구간은 샷에만 남음: 저장 실패면 전체를 분석하지 않고 멈춤
        if (pickResult.analysisRange != null) {
          hasRangeSaveFailed = true;
          return null;
        }
        return createNewVideoSession(sourceVideoPath);
      },
    );
  }

  /// 남은 분석 수·합친 길이 확인 > 가져오기 시작 (기다리지 않음, 진행·취소는 분석 카드) > 시작했는지
  Future<bool> _startBatchImport(List<String> pickedVideoPaths) async {
    if (!mounted) return false;
    final List<String> videoPaths = await confirmNewVideoBatch(
      context,
      ref,
      pickedVideoPaths,
      readVideoDuration: videoPicker.readVideoDuration,
    );
    if (videoPaths.isEmpty) return false;
    unawaited(
      analysisCoordinator.importVideos(
        videoPaths,
        readVideoAspectRatio: videoPicker.readVideoAspectRatio,
      ),
    );
    return true;
  }

  /// 예약된 삭제 실행 > 영상 열기 > 여러 개면 남은 분석 수·합친 길이 확인 뒤 가져오기 시작(기다리지 않음, 진행은 분석 카드), 한 개면 편집 화면(닫은 뒤 임시 사본 삭제), 실패 시 오류 한 줄
  Future<void> openEditor({
    required Future<SwingVideoPickResult> Function() openVideo,
    // null 이면 열지 않음 (남은 분석 수 부족, 구간 저장 실패)
    required Future<EditorSession?> Function(SwingVideoPickResult pickResult)
    createSession,
  }) async {
    if (isOpeningVideo) return;
    commitPendingDeletion();
    setState(() {
      isOpeningVideo = true;
      hasOpenFailed = false;
      hasRangeSaveFailed = false;
      skippedVideoCount = 0;
    });
    final VideoImportNotifier importNotifier = ref.read(
      videoImportProvider.notifier,
    );
    SwingVideoPickResult pickResult = const SwingVideoPickResult.failed();
    EditorSession? session;
    // true 면 가져오기 상태를 이어받은 쪽이 있음 (여러 개 가져오기 시작)
    bool isImportStarted = false;
    bool hasOpenError = false;
    int skippedCount = 0;
    try {
      pickResult = await openVideo();
      // 취소로 남은 복사를 멈춘 경우는 건너뛴 영상 안내를 따로 하지 않음 (분석 카드가 개수를 알림)
      skippedCount = importNotifier.isCancelRequested
          ? 0
          : pickResult.skippedCount;
      if (pickResult.status == SwingVideoPickStatus.multiple) {
        isImportStarted = await _startBatchImport(pickResult.videoPaths);
      } else {
        // 편집 대상을 만드는 동안 가져오는 중 카드를 남기지 않음
        importNotifier.resetToIdle();
        if (pickResult.controller != null) {
          session = await createSession(pickResult);
        }
      }
    } catch (error) {
      AppLogger.error('video import', 'open failed', error: error);
      hasOpenError = true;
    } finally {
      // 취소·거절·실패 등 어느 길로 끝나도 대기 상태 (#997)
      if (!isImportStarted) importNotifier.resetToIdle();
    }
    final controller = pickResult.controller;
    if (!mounted) {
      await controller?.dispose();
      return;
    }
    setState(() {
      isOpeningVideo = false;
      hasOpenFailed =
          hasOpenError || pickResult.status == SwingVideoPickStatus.failed;
      skippedVideoCount = skippedCount;
    });
    if (controller == null) return;
    if (session == null) {
      await controller.dispose();
      return pickResult.releaseTemporaryVideos(); // 열지 않는 영상의 받은 사본·SDR 사본
    }
    ref.read(editorSessionProvider.notifier).open(session);
    // 컨트롤러 소유권 이전 (EditorPage가 dispose)
    await Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        // 편집 화면은 필름·프레임 밀기와 겹치지 않게 가장자리 뒤로 밀기 없음
        canSwipeBack: false,
        builder: (BuildContext context) => EditorPage(controller: controller),
      ),
    );
    if (session.shotId != null) await pickResult.releaseTemporaryVideos();
    if (mounted) {
      await ref.read(adCoordinatorProvider.notifier).showReturnAdIfPending();
    }
  }
}
