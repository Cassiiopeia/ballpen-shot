import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/supported_slow_factor.dart';
import 'package:ballpen_shot/features/library/domain/output_timeline.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/active_editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/application/video_editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/video_export_defaults_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/presentation/export/shot_video_export_launcher.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_range_choice.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_screen_layout.dart';
import 'package:ballpen_shot/features/field_feedback/presentation/widgets/field_feedback_button.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 편집 화면: 영상 위 궤적 편집, 새 영상이면 자동 감지 시작, 닫을 때 샷 저장, 컨트롤러·시계 소유와 정리
/// 편집 대상은 화면을 열기 전 editorSessionProvider에 지정 (구간 고르기 세션이면 영상과 가위만)
class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({
    super.key,
    required this.controller,
    this.describeRangeEstimate,
  });

  // 분석 전 구간 고르기에서 고른 길이의 예상 시간 문구 (null 이면 줄 없음)
  final String? Function(Duration rangeDuration)? describeRangeEstimate;

  // initialize가 끝난 컨트롤러 (이 화면이 dispose)
  final VideoPlayerController controller;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage>
    with SingleTickerProviderStateMixin {
  // 첫 장면을 그리기 위한 탐색 위치 (약 1프레임)
  static const int _firstFrameSeekMicroseconds = 33000;

  late final VideoEditorPlayback _playback;
  late final ActiveEditorPlayback _activePlayback = ref.read(
    activeEditorPlaybackProvider,
  );
  // 연 때의 값 (닫히는 동안 다음 편집 세션이 열려도 화면 유지)
  late final bool _isChoosingAnalysisRange;
  bool _isSavingShot = false;
  // 보관함에 저장하기 전에 영상을 갤러리에 담음
  bool _hasUnrecordedGallerySave = false;

  @override
  void initState() {
    super.initState();
    _isChoosingAnalysisRange = ref
        .read(editorSessionProvider)
        .isChoosingAnalysisRange;
    _playback = VideoEditorPlayback(
      controller: widget.controller,
      tickerProvider: this,
    );
    _activePlayback.attach(_playback);
    // 저장해 둔 소리 끄기도 열자마자 미리보기에 반영
    ref.listenManual<bool>(
      editorProvider.select((EditorState state) => state.clipEdit.isSoundMuted),
      (_, bool isMuted) => _playback.setSoundMuted(isMuted: isMuted),
      fireImmediately: true,
    );
    // 치는 순간 느리게도 미리보기에 반영
    ref.listenManual<(double, List<BallFlight>)>(
      editorProvider.select(
        (EditorState state) =>
            (state.clipEdit.supportedSlowFactor, state.flights),
      ),
      (_, (double, List<BallFlight>) next) => _playback.setSlowWindows(
        next.$1 < 1
            ? OutputTimeline.slowWindowsOf(next.$2)
            : const <(Duration, Duration)>[],
        factor: next.$1,
      ),
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showSavedLine();
      _startAutoTrack();
      ref
          .read(editorProvider.notifier)
          .attachVideoDuration(widget.controller.value.duration);
      _playback.usePlayableRange(ref.read(editorPlayableRangeProvider));
      _loadVideoTraits();
    });
  }

  /// 영상 메타데이터: 프레임률(프레임 이동·번호·표시 단위), 화면 길이 (못 읽으면 기본값 유지)
  Future<void> _loadVideoTraits() async {
    final String? videoPath = ref.read(editorSessionProvider).analysisVideoPath;
    if (videoPath == null) return;
    try {
      final ExportSourceVideoInfo videoInfo = await ref
          .read(exportSourceVideoReaderProvider)
          .read(videoPath);
      if (!mounted) return;
      setState(() {
        _playback
          ..useVideoFramesPerSecond(videoInfo.framesPerSecond)
          ..usePictureDuration(videoInfo.duration);
      });
      ref
          .read(editorProvider.notifier)
          .attachVideoDuration(_playback.videoDuration);
      _playback.usePlayableRange(ref.read(editorPlayableRangeProvider));
    } catch (error) {
      AppLogger.warning(
        'editor playback',
        'video traits read failed > fallback : '
            'reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 저장된 타구가 있으면 첫 타구의 완성 선 장면에서 시작 (0:00 은 선이 안 보임), 없으면 첫 장면
  void _showSavedLine() {
    if (!mounted) return;
    final List<BallFlight> flights = ref.read(editorProvider).flights;
    if (flights.isNotEmpty) {
      _playback.showCompleteLine(flights.first);
    } else {
      // 재생 전에는 영상이 검게 남는 기기가 있어 첫 장면 탐색
      _playback.seekTo(Duration(microseconds: _firstFrameSeekMicroseconds));
    }
  }

  /// 새 영상은 자동 분석 시작(바로 분석하는 등급만, 대기열에서 끝난 결과가 있으면 그대로 사용), 저장된 샷은 분석 버튼만 준비 (웹은 경로가 없고, 구간 고르기는 분석 전이라 제외)
  void _startAutoTrack() {
    if (!mounted) return;
    final EditorSession session = ref.read(editorSessionProvider);
    final String? analysisVideoPath = session.analysisVideoPath;
    if (analysisVideoPath == null || session.isChoosingAnalysisRange) return;
    final AutoTrackNotifier notifier = ref.read(autoTrackProvider.notifier);
    final AutoTrackResult? analysisResult = session.analysisResult;
    if (session.shotId == null && analysisResult != null) {
      notifier.useFinishedResult(analysisVideoPath, analysisResult);
    } else if (session.shotId == null &&
        ref.read(featureAccessProvider).canAutoStartAnalysis) {
      notifier.start(analysisVideoPath);
    } else {
      notifier.prepare(analysisVideoPath);
    }
  }

  @override
  void dispose() {
    _activePlayback.detach(_playback);
    _playback.dispose();
    widget.controller.dispose();
    super.dispose();
  }

  /// 저장하고 닫기: 샷 저장(새 샷 또는 갱신) > 보관함으로 복귀(분석 대기열 분석 중이면 칸 강조 알림), 실패 시 다시 시도 확인
  Future<void> _saveAndClose() async {
    if (_isSavingShot) return;
    final String? savedShotId = await _saveShotBlockingInput();
    if (!mounted) return;
    if (savedShotId != null) {
      if (_hasUnrecordedGallerySave) {
        unawaited(
          ref.read(shotLibraryProvider.notifier).markGallerySaved(savedShotId),
        );
      }
      _noticeSavedToLibrary(savedShotId);
      Navigator.of(context).pop();
      return;
    }
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool shouldRetry = await showBsConfirmDialog(
      context: context,
      title: texts.editorSaveFailed,
      confirmLabel: texts.commonRetry,
      cancelLabel: texts.commonCancel,
    );
    if (shouldRetry && mounted) await _saveAndClose();
  }

  /// 보관함 알림: 화면 밖 분석이 대기·진행 중이면 그 안내 (편집 화면 안 분석은 닫으면 멈춰 제외), 아니면 저장 안내 + 영상 저장 동작
  void _noticeSavedToLibrary(String savedShotId) {
    final EditorSession session = ref.read(editorSessionProvider);
    final LibraryNoticeNotifier notice = ref.read(
      libraryNoticeProvider.notifier,
    );
    // 고른 타격 순간 분석은 편집 화면 안이라 닫으면 멈춤
    final AutoTrackState autoTrackState = ref.read(autoTrackProvider);
    final bool isAnalyzing =
        autoTrackState.status == AutoTrackStatus.analyzing &&
        !autoTrackState.isAnalyzingPickedImpact;
    if (session.shotId != null && session.analysisLink != null && isAnalyzing) {
      notice.showEditSavedWhileAnalyzing(savedShotId);
      return;
    }
    // 영상 저장 버튼이 켜지는 조건과 같음 (영상 파일이 있고 궤적이 있음)
    final bool canSaveVideo =
        session.analysisVideoPath != null &&
        !kIsWeb &&
        ref.read(editorProvider).hasAnyPoint;
    notice.showShotSaved(savedShotId, canSaveVideo: canSaveVideo);
  }

  /// 입력을 막고 샷 저장 > 저장한 샷 id (입력은 성공·실패 모두 다시 풂)
  Future<String?> _saveShotBlockingInput() async {
    setState(() => _isSavingShot = true);
    try {
      return await _saveShot();
    } finally {
      if (mounted) setState(() => _isSavingShot = false);
    }
  }

  /// 샷 저장 > 저장한 샷 id (실패면 null)
  Future<String?> _saveShot() async {
    try {
      final EditorSession session = ref.read(editorSessionProvider);
      final ShotContent content = ref
          .read(editorProvider.notifier)
          .contentToSave(shouldLeaveOutDrafts: session.analysisLink != null);
      final String savedShotId = await ref
          .read(shotLibraryProvider.notifier)
          .saveShot(
            shotId: session.shotId,
            sourceVideoPath: session.sourceVideoPath,
            videoAspectRatio: widget.controller.value.aspectRatio,
            content: content,
          );
      AppLogger.info(
        'shot library save',
        session.shotId == null ? 'created new shot' : 'updated shot',
      );
      return savedShotId;
    } catch (error) {
      AppLogger.error(
        'shot library save',
        'failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return null;
    }
  }

  /// 영상 저장 버튼: 궤적 표시 방식 정하기(편집 화면의 전체 궤적, 아니면 설정 기본값) > 공통 저장 시트 열기
  Future<void> _onExportPressed() async {
    final String? sourceVideoPath = ref
        .read(editorSessionProvider)
        .analysisVideoPath;
    if (sourceVideoPath == null) return;
    // 편집 화면에서 전체 궤적을 켰으면 그대로, 아니면 설정의 기본값
    final VideoExportOptionsNotifier optionsNotifier = ref.read(
      videoExportOptionsProvider.notifier,
    );
    optionsNotifier.select(
      ref
          .read(videoExportOptionsProvider)
          .copyWith(
            trajectoryDisplay: ref.read(editorProvider).isFullPathVisible
                ? ExportTrajectoryDisplay.showFullPath
                : ref.read(videoExportDefaultsProvider).trajectoryDisplay,
          ),
    );
    final VideoPlayerValue videoValue = widget.controller.value;
    final int sourceVideoBytes = await File(sourceVideoPath).length();
    if (!mounted) return;
    await showShotVideoExportSheet(
      context,
      ref,
      sourceVideoPath: sourceVideoPath,
      videoAspectRatio: videoValue.aspectRatio,
      sourceVideo: ExportSourceVideoInfo(
        // 플레이어가 아니라 영상 정보에서 읽은 값 (겹침 그림을 프레임마다 그리는 기준, #532)
        framesPerSecond: _playback.videoFramesPerSecond,
        // 소리가 화면보다 긴 영상은 화면 길이 (#1133)
        duration: _playback.videoDuration,
        shortSidePixels: videoValue.size.shortestSide.round(),
        fileBytes: sourceVideoBytes,
      ),
      readContent: () => ref.read(editorProvider).currentContent,
      onSavedToGallery: _createGallerySaveNote(),
      canChooseMirror: true,
    );
  }

  /// 갤러리 저장 기록: 저장된 샷은 바로(화면을 나가도), 새 영상은 보관함에 저장할 때
  void Function() _createGallerySaveNote() {
    final ShotLibraryNotifier library = ref.read(shotLibraryProvider.notifier);
    final String? shotId = ref.read(editorSessionProvider).shotId;
    return () {
      if (shotId == null) {
        _hasUnrecordedGallerySave = true;
        return;
      }
      unawaited(library.markGallerySaved(shotId));
    };
  }

  ShotContent? _readStoredContent() {
    final String? shotId = ref.read(editorSessionProvider).shotId;
    if (shotId == null) return null;
    return ref.read(shotLibraryProvider).value?.findShot(shotId)?.content;
  }

  ShotContent? _watchStoredContent() {
    final String? shotId = ref.watch(
      editorSessionProvider.select((EditorSession session) => session.shotId),
    );
    if (shotId == null) return null;
    return ref.watch(
      shotLibraryProvider.select(
        (library) => library.value?.findShot(shotId)?.content,
      ),
    );
  }

  /// 편집 시작 뒤 바뀌었고, 보관함에 저장된 샷 내용과도 다른지
  static bool _hasUnstoredChanges(EditorState state, ShotContent? stored) =>
      state.hasUnsavedChanges &&
      !(stored != null && state.currentContent.hasSameUserEditAs(stored));

  /// 손대지 않은 분석 결과뿐인 새 영상: 묻지 않고 닫을 수 있는지 (#385)
  /// 분석 목록에서 연 결과는 목록에서 다시 열 수 있어 그대로 닫고, 그 외는 샷으로 저장해 보존 (저장 실패면 false)
  Future<bool> _keepAutoResultOnClose() async {
    final EditorSession session = ref.read(editorSessionProvider);
    final bool isNewVideo = session.shotId == null;
    if (!isNewVideo ||
        !ref.read(editorProvider.notifier).hasOnlyUntouchedAutoResults) {
      return false;
    }
    if (session.analysisResult != null) return true;
    if (!ref.read(isShotLibrarySupportedProvider)) return false;
    return await _saveShotBlockingInput() != null;
  }

  /// 닫기: 저장 안 한 변경이 있으면 확인 후 닫음
  Future<void> _onClosePressed() async {
    if (_isSavingShot) return;
    final bool hasUnstoredChanges = _hasUnstoredChanges(
      ref.read(editorProvider),
      _readStoredContent(),
    );
    if (hasUnstoredChanges && await _keepAutoResultOnClose()) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (!mounted) return;
    if (!hasUnstoredChanges) {
      Navigator.of(context).pop();
      return;
    }
    // 보관함을 못 쓰는 환경(웹)은 버릴지만 확인
    final bool canSaveShot = ref.read(isShotLibrarySupportedProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool? isConfirmChosen = await showBsChoiceDialog(
      context: context,
      title: texts.editorCloseQuestion,
      message: texts.editorDiscardMessage,
      confirmLabel: canSaveShot ? texts.editorSave : texts.editorDiscard,
      cancelLabel: canSaveShot ? texts.editorDiscard : texts.commonCancel,
    );
    // 바깥 탭 = 계속 편집
    if (isConfirmChosen == null || !mounted) return;
    if (canSaveShot && isConfirmChosen) {
      await _saveAndClose();
    } else if (canSaveShot || isConfirmChosen) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // 구간 고르기: 영상과 가위만 (결과는 고른 AnalysisRange, 닫으면 null)
    if (_isChoosingAnalysisRange) {
      return Scaffold(
        backgroundColor: BsColors.background,
        body: EditorRangeChoice(
          playback: _playback,
          video: VideoPlayer(widget.controller),
          videoAspectRatio: widget.controller.value.aspectRatio,
          describeRangeEstimate: widget.describeRangeEstimate,
        ),
      );
    }
    ref.listen<double>(
      editorProvider.select((EditorState state) => state.playbackSpeed),
      (_, double playbackSpeed) => _playback.setPlaybackSpeed(playbackSpeed),
    );
    // 자른 구간으로 재생·이동 한정 (자르기 편집 중에는 전체)
    ref.listen(
      editorPlayableRangeProvider,
      (_, range) => _playback.usePlayableRange(range),
    );
    // 분석 결과는 화면 밖 기록기가 먼저 저장 > 저장된 샷과 같으면 닫기 확인 없음
    final ShotContent? storedContent = _watchStoredContent();
    final bool hasUnstoredChanges = ref.watch(
      editorProvider.select(
        (EditorState state) => _hasUnstoredChanges(state, storedContent),
      ),
    );
    final bool isShotLibrarySupported = ref.watch(
      isShotLibrarySupportedProvider,
    );
    // 영상 파일 경로가 있어야 합성 가능 (웹은 없음)
    final bool canExportVideo =
        ref.watch(
          editorSessionProvider.select(
            (EditorSession session) => session.analysisVideoPath != null,
          ),
        ) &&
        !kIsWeb;
    return PopScope(
      canPop: !hasUnstoredChanges && !_isSavingShot,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _onClosePressed();
      },
      child: Scaffold(
        // 입력 시트의 키보드가 올라와도 영상 크기 유지
        resizeToAvoidBottomInset: false,
        backgroundColor: BsColors.background,
        // 저장하는 동안의 편집은 저장본에 없이 닫혀 사라지므로 입력을 막음
        body: AbsorbPointer(
          absorbing: _isSavingShot,
          child: EditorScreenLayout(
            playback: _playback,
            video: VideoPlayer(widget.controller),
            videoAspectRatio: widget.controller.value.aspectRatio,
            onClosePressed: _onClosePressed,
            isShotSaveSupported: isShotLibrarySupported,
            onExportPressed: canExportVideo ? _onExportPressed : null,
            isSavingShot: _isSavingShot,
            testBuildAction: _buildFieldFeedbackButtonOrNull(),
          ),
        ),
      ),
    );
  }

  /// 현장 피드백 버튼: 현장 피드백 빌드(상수)이고 원본 영상 파일이 있을 때만 (정식 빌드는 코드가 빠짐, #184)
  Widget? _buildFieldFeedbackButtonOrNull() {
    if (!AppBuildFlavor.canSendFieldFeedback) return null;
    final String? videoPath = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisVideoPath,
      ),
    );
    if (videoPath == null) return null;
    return FieldFeedbackButton(
      videoPath: videoPath,
      readPlaybackPosition: () => widget.controller.value.position,
      readEditorResult: _readEditorResult,
    );
  }

  /// 화면에 올라온 분석 결과 (대기열에서 끝난 결과가 있으면 그것, 없으면 지금 감지 상태의 타구)
  AutoTrackResult _readEditorResult() {
    final AutoTrackResult? sessionResult = ref
        .read(editorSessionProvider)
        .analysisResult;
    if (sessionResult != null) return sessionResult;
    final AutoTrackState autoTrackState = ref.read(autoTrackProvider);
    return AutoTrackResult(
      confirmedShots: autoTrackState.confirmedShots,
      possibleShots: autoTrackState.possibleShots,
      framesPerSecond: 0,
      stageMilliseconds: const <String, int>{},
    );
  }
}
