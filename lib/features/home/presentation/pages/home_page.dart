import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/presentation/new_video_gate.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_job_leading.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_settings_button.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_queue_sheet.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/presentation/export/shot_video_export_launcher.dart';
import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_outside_app_host.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_analysis_bar.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_pick_video_action.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_start_view.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/shared_video_host.dart';
import 'package:ballpen_shot/features/intro/application/intro_gate_notifier.dart';
import 'package:ballpen_shot/features/intro/presentation/pages/intro_page.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_deletion_toast_layer.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_skeleton.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_view.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 홈 화면: 첫 실행이면 소개, 그다음 저장한 샷이 있으면 보관함, 없으면(또는 웹) 시작 화면
/// 영상 고르기·샷 열기 > 편집 대상 지정 > 편집 화면 이동
/// 고른 영상은 바로 샷이 되어 대기열에서 분석 (한 개면 편집 화면으로, 여러 개면 보관함에 남음)
/// 샷 삭제 알림은 본문 위 층(ShotDeletionToastLayer), 다른 화면으로 이동하면 예약된 삭제를 바로 실행
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.videoPicker = const SwingVideoPicker()});

  final SwingVideoPicker videoPicker;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

/// 홈 본문 종류: loading 보관함 읽는 중, intro 첫 실행 소개, start 시작 화면, library 보관함
enum _HomeBody { loading, intro, start, library }

class _HomePageState extends ConsumerState<HomePage> {
  static const ShotLibraryService _libraryService = ShotLibraryService();

  bool _isOpeningVideo = false;
  bool _hasOpenFailed = false;
  // 마지막으로 고른 영상 중 가져오지 못해 건너뛴 수
  int _skippedVideoCount = 0;

  @override
  void initState() {
    super.initState();
    ref.read(adCoordinatorProvider.notifier).scheduleWarmUp();
    // 지난 구매·환불을 반영하고 구매 결과 스트림을 열어 둠
    unawaited(ref.read(proPurchaseProvider.notifier).syncOwnership());
    // 지난 실행이 가져오는 중에 끊겼으면 빠진 영상 수를 한 번 안내
    unawaited(ref.read(videoImportProvider.notifier).restoreInterruptedRun());
  }

  /// 되돌리기 기간 중인 삭제를 지금 실행 (알림이 가려지는 화면 이동)
  void _commitPendingDeletion() {
    ref.read(shotDeletionProvider.notifier).commitPendingDeletion();
  }

  BackgroundAnalysisCoordinator get _analysisCoordinator =>
      ref.read(backgroundAnalysisCoordinatorProvider);

  /// 소개 마지막 버튼: 소개 끝냄 저장 > 영상 고르기 (권한은 고르기에서 처음 물음)
  Future<void> _onIntroFinished() async {
    await ref.read(introGateProvider.notifier).finish();
    if (mounted) await _onPickVideoPressed();
  }

  Future<void> _onPickVideoPressed() async {
    if (!await confirmVideoPicking(context, ref) || !mounted) return;
    final VideoImportNotifier importNotifier = ref.read(
      videoImportProvider.notifier,
    );
    importNotifier.dismissNotice();
    return _openImportedVideo(
      openVideo: () => widget.videoPicker.pickAndOpen(
        onCopyStarted: importNotifier.beginPreparing,
      ),
      shouldRunNext: true,
    );
  }

  /// 공유받은 영상: 고른 영상과 같은 흐름, 분석은 대기 줄 끝 (분석 중인 묶음의 순서 유지, #332)
  Future<void> _onSharedVideosReceived(List<String> videoPaths) =>
      _openImportedVideo(
        openVideo: () => widget.videoPicker.openReceivedVideos(videoPaths),
        shouldRunNext: false,
      );

  /// 새 영상 가져오기: 선택·초기화 > 남은 분석 수 확인 > 샷 만들기·분석 예약 > 그 샷 편집 (샷을 만들 수 없으면 기본 스타일로 새 편집)
  Future<void> _openImportedVideo({
    required Future<SwingVideoPickResult> Function() openVideo,
    required bool shouldRunNext,
  }) {
    return _openEditor(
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
            : await _analysisCoordinator.importVideo(
                sourceVideoPath: sourceVideoPath,
                videoAspectRatio: videoAspectRatio,
                shouldRunNext: shouldRunNext,
              );
        return shot == null
            ? await _createNewVideoSession(sourceVideoPath)
            : _createShotSession(shot);
      },
    );
  }

  /// 샷 열기: 예전 HDR 영상 SDR 교체(원본 보존) > 저장된 영상 사본 초기화 > 이어서 편집 (거듭 꺼져 멈춘 샷은 열지 않고 이어서 분석)
  Future<void> _onShotPressed(Shot shot) {
    if (shot.analysis?.isPausedByInterruptions ?? false) {
      return _analysisCoordinator.resumePausedShot(shot.id);
    }
    final String? videoFilePath = _resolveVideoFilePath(shot);
    return _openEditor(
      openVideo: () async {
        if (videoFilePath == null) return const SwingVideoPickResult.failed();
        final ShotLibraryNotifier notifier = ref.read(
          shotLibraryProvider.notifier,
        );
        await notifier.convertStoredVideoToSdrIfHdr(shot.id);
        return widget.videoPicker.openVideoFile(videoFilePath);
      },
      createSession: (_) async => _createShotSession(shot),
    );
  }

  /// 고른 타구를 한 영상으로 저장 (영상 하나라도 못 읽으면 오류 한 줄)
  Future<void> _onJoinShotsPressed(List<Shot> shots) async {
    _commitPendingDeletion();
    final bool isOpened = await showShotJoinExportSheet(
      context,
      ref,
      shots: shots,
      resolveVideoFilePath: _resolveVideoFilePath,
    );
    if (mounted) setState(() => _hasOpenFailed = !isOpened);
  }

  /// 보관함 영상 저장: 예약된 삭제 실행 > 저장된 영상 정보 읽기 > 편집 화면과 같은 저장 시트 (저장된 궤적으로 합성, 읽기 실패 시 오류 한 줄)
  Future<void> _onExportShotPressed(Shot shot) async {
    final String? videoFilePath = _resolveVideoFilePath(shot);
    if (_isOpeningVideo) return;
    _commitPendingDeletion();
    // 저장 위치를 모르는 샷은 열기 실패 안내
    setState(() => _hasOpenFailed = videoFilePath == null);
    if (videoFilePath == null) return;
    final ExportSourceVideoInfo sourceVideo;
    try {
      sourceVideo = await ref
          .read(exportSourceVideoReaderProvider)
          .read(videoFilePath);
    } catch (error) {
      AppLogger.error(
        'library video export',
        'source read failed',
        error: error,
      );
      if (mounted) setState(() => _hasOpenFailed = true);
      return;
    }
    if (!mounted) return;
    await showShotVideoExportSheet(
      context,
      ref,
      sourceVideoPath: videoFilePath,
      videoAspectRatio: shot.videoAspectRatio,
      sourceVideo: sourceVideo,
      readContent: () => shot.content,
    );
    if (mounted) {
      await ref.read(adCoordinatorProvider.notifier).showReturnAdIfPending();
    }
  }

  String? _resolveVideoFilePath(Shot shot) =>
      _readLibrary()?.resolveFilePath(shot.videoRelativePath);

  /// 저장된 샷 편집 대상: 그 샷의 화면 밖 분석을 따라가는 연결 포함
  EditorSession _createShotSession(Shot shot) => EditorSession.savedShot(
    shot,
    savedVideoPath: _resolveVideoFilePath(shot),
    analysisLink: _analysisCoordinator.createEditorLink(shot.id),
  );

  /// 분석 목록에서 작업 열기: 샷이면 그 샷 편집, 샷이 없으면(끝난 작업) 결과를 편집기로 넘겨 다시 분석하지 않음
  Future<void> _onJobPressed(AnalysisJob job) {
    final Shot? shot = _findJobShot(job);
    if (shot != null) return _onShotPressed(shot);
    return _openEditor(
      openVideo: () => widget.videoPicker.openVideoFile(job.videoPath),
      createSession: (SwingVideoPickResult pickResult) =>
          _createNewVideoSession(job.videoPath, finishedJob: job),
    );
  }

  /// 샷 없는 새 편집 대상: 기본 스타일, 설정의 좌우 반전
  Future<EditorSession> _createNewVideoSession(
    String? sourceVideoPath, {
    AnalysisJob? finishedJob,
  }) async {
    final bool isMirrored = await ref
        .read(newShotMirrorProvider.notifier)
        .readIsMirrored();
    return EditorSession.newVideo(
      sourceVideoPath: sourceVideoPath,
      defaultStyle: ref.read(newVideoStyleProvider),
      isMirrored: isMirrored,
      analysisResult: finishedJob?.autoTrackResult,
    );
  }

  /// 분석 목록에서 실패한 작업 다시 분석: 샷이면 확인 뒤 대기 줄 맨 앞, 샷이 없으면 대기 줄 끝
  void _onRetryJobPressed(AnalysisJob job) {
    final String? shotId = job.shotId;
    if (shotId != null) {
      unawaited(_reanalyzeSelectedShots(<String>[shotId], isSingle: true));
      return;
    }
    ref.read(analysisQueueProvider.notifier).retry(job.id);
  }

  /// 보관함 다시 분석: 다시 찾기 확인을 통과한 샷만
  Future<void> _reanalyzeSelectedShots(
    List<String> shotIds, {
    bool isSingle = false,
  }) async {
    final List<String> accepted = await confirmRefinds(context, ref, shotIds);
    if (!mounted || accepted.isEmpty) return;
    // 실패한 한 건 다시 시도는 대기 줄 맨 앞, 보관함 다시 분석은 궤적 교체
    await (isSingle
        ? _analysisCoordinator.reanalyzeShot(accepted.single)
        : _analysisCoordinator.reanalyzeShots(accepted));
  }

  /// 분석 목록에서 대기·분석 중인 작업 취소: 샷이면 분석 기록도 지움
  void _onCancelJobPressed(AnalysisJob job) {
    final String? shotId = job.shotId;
    if (shotId != null) {
      _analysisCoordinator.cancelAnalysis(shotId);
      return;
    }
    ref.read(analysisQueueProvider.notifier).cancel(job.id);
  }

  Shot? _findJobShot(AnalysisJob job) {
    final String? shotId = job.shotId;
    return shotId == null ? null : _readLibrary()?.findShot(shotId);
  }

  /// 분석 줄 누름: 예약된 삭제 실행 > 목록 시트 (샷이면 샷 이름·그림, 아니면 파일 이름·영상 아이콘)
  void _onAnalysisBarPressed() {
    _commitPendingDeletion();
    final AppLocalizations texts = AppLocalizations.of(context);
    showAnalysisQueueSheet(
      context,
      AnalysisJobRowSource(
        buildCourse: (Animation<double> progress) => TrajectoryCourse(
          style: ref.read(newVideoStyleProvider),
          progress: progress,
        ),
        readTitle: (AnalysisJob job) => readAnalysisJobTitle(
          texts,
          job,
          shot: _findJobShot(job),
          libraryShots: _readLibrary()?.shots,
        ),
        buildLeading: (AnalysisJob job) => AnalysisJobLeading(
          shot: _findJobShot(job),
          thumbnailFilePath: _readLibrary()?.resolveFilePath(
            _findJobShot(job)?.thumbnailRelativePath,
          ),
        ),
        onOpenPressed: _onJobPressed,
        onRetryPressed: _onRetryJobPressed,
        onCancelPressed: _onCancelJobPressed,
        readBackgroundLine: () => readAnalysisBackgroundLine(texts, ref),
      ),
    );
  }

  /// 저장할 수 없는 환경(웹)에서는 보관함을 읽지 않음
  ShotLibraryState? _readLibrary() {
    if (!ref.read(isShotLibrarySupportedProvider)) return null;
    return ref.read(shotLibraryProvider).value;
  }

  /// 예약된 삭제 실행 > 영상 열기 > 여러 개면 남은 분석 수 확인 뒤 가져오기 시작(기다리지 않음, 진행은 분석 줄), 한 개면 편집 화면(닫은 뒤 임시 사본 삭제), 실패 시 오류 한 줄
  Future<void> _openEditor({
    required Future<SwingVideoPickResult> Function() openVideo,
    // null 이면 열지 않음 (남은 분석 수 부족)
    required Future<EditorSession?> Function(SwingVideoPickResult pickResult)
    createSession,
  }) async {
    if (_isOpeningVideo) return;
    _commitPendingDeletion();
    setState(() {
      _isOpeningVideo = true;
      _hasOpenFailed = false;
      _skippedVideoCount = 0;
    });
    final SwingVideoPickResult pickResult = await openVideo();
    final controller = pickResult.controller;
    EditorSession? session;
    if (pickResult.status == SwingVideoPickStatus.multiple) {
      final List<String> videoPaths = mounted
          ? await confirmNewVideos(context, ref, pickResult.videoPaths)
          : const <String>[];
      // 하나씩 넣는 동안 홈을 막지 않음 (진행·취소는 분석 줄 자리)
      if (videoPaths.isNotEmpty) {
        unawaited(
          _analysisCoordinator.importVideos(
            videoPaths,
            readVideoAspectRatio: widget.videoPicker.readVideoAspectRatio,
          ),
        );
      }
    } else {
      ref.read(videoImportProvider.notifier).resetToIdle();
      if (controller != null) session = await createSession(pickResult);
    }
    if (!mounted) {
      await controller?.dispose();
      return;
    }
    setState(() {
      _isOpeningVideo = false;
      _hasOpenFailed = pickResult.status == SwingVideoPickStatus.failed;
      // 취소로 남은 복사를 멈춘 경우는 건너뛴 영상 안내를 따로 하지 않음 (분석 줄이 개수를 알림)
      _skippedVideoCount =
          ref.read(videoImportProvider.notifier).isCancelRequested
          ? 0
          : pickResult.skippedCount;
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

  /// 삭제 대기 중인 샷만 남았으면 시작 화면 (되돌리면 보관함으로)
  _HomeBody _watchHomeBody() {
    // 첫 실행 소개: 읽는 동안은 로딩, 새 사용자만 소개 (기존 사용자는 조용히 건너뜀)
    final AsyncValue<IntroGate> introGate = ref.watch(introGateProvider);
    if (introGate.isLoading) return _HomeBody.loading;
    if (introGate.value == IntroGate.show) return _HomeBody.intro;
    if (!ref.watch(isShotLibrarySupportedProvider)) return _HomeBody.start;
    final Set<String> hiddenShotIds = ref.watch(
      shotDeletionProvider.select(
        (ShotDeletionState deletion) => deletion.hiddenShotIds,
      ),
    );
    return ref.watch(
      shotLibraryProvider.select((AsyncValue<ShotLibraryState> library) {
        final ShotLibraryState? libraryState = library.value;
        // 읽기 실패는 시작 화면으로 (영상 편집은 계속 가능)
        if (libraryState == null) {
          return library.isLoading ? _HomeBody.loading : _HomeBody.start;
        }
        return _libraryService
                .excludeShots(libraryState.shots, hiddenShotIds)
                .isEmpty
            ? _HomeBody.start
            : _HomeBody.library;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 편집 화면을 오가도 분석 결과 저장이 이어지게 유지
    ref.watch(backgroundAnalysisCoordinatorProvider);
    final _HomeBody homeBody = _watchHomeBody();
    final bool isAnalysisBarVisible = ref.watch(
      analysisQueueProvider.select(
        (List<AnalysisJob> jobs) =>
            AnalysisQueueSummary.fromJobs(jobs).isVisible,
      ),
    );
    return AnalysisOutsideAppHost(
      child: SharedVideoHost(
        videoPicker: widget.videoPicker,
        isOpeningVideo: () => _isOpeningVideo,
        onOpenRequested: _onSharedVideosReceived,
        child: Scaffold(
          body: ShotDeletionToastLayer(
            isAnalysisBarVisible: isAnalysisBarVisible,
            onNoticeActionPressed: _onExportShotPressed,
            child: _buildBody(homeBody),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(_HomeBody homeBody) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: KeyedSubtree(
        key: ValueKey<_HomeBody>(homeBody),
        child: switch (homeBody) {
          _HomeBody.loading => const ShotLibrarySkeleton(),
          _HomeBody.intro => IntroPage(
            isReplay: false,
            onFinished: _onIntroFinished,
            onSkipped: () => ref.read(introGateProvider.notifier).finish(),
          ),
          _HomeBody.start => HomeStartView(
            analysisBar: HomeAnalysisBar(onPressed: _onAnalysisBarPressed),
            pickVideoAction: _buildPickVideoAction(isFloating: false),
            topTrailing: _buildSettingsButton(),
          ),
          _HomeBody.library => ShotLibraryView(
            onShotPressed: _onShotPressed,
            onExportShotPressed: _onExportShotPressed,
            onJoinShotsPressed: _onJoinShotsPressed,
            analysisBar: HomeAnalysisBar(onPressed: _onAnalysisBarPressed),
            headerTrailing: Padding(
              padding: const EdgeInsets.only(right: BsSpacing.sm),
              child: _buildSettingsButton(),
            ),
            onReanalyzeShotsPressed: (List<String> shotIds) =>
                unawaited(_reanalyzeSelectedShots(shotIds)),
            bottomAction: _buildPickVideoAction(isFloating: true),
          ),
        },
      ),
    );
  }

  /// 설정 진입 버튼 (시작 화면 오른쪽 위, 보관함 머리 줄), 누르면 예약된 삭제 먼저 실행
  Widget _buildSettingsButton() =>
      HomeSettingsButton(onBeforeOpen: _commitPendingDeletion);

  Widget _buildPickVideoAction({required bool isFloating}) {
    return HomePickVideoAction(
      // 가져오는 중 표시는 분석 줄 자리가 맡음 (같은 말을 두 번 하지 않음)
      isOpeningVideo:
          _isOpeningVideo && !ref.watch(videoImportProvider).isRunning,
      hasOpenFailed: _hasOpenFailed,
      skippedVideoCount: _skippedVideoCount,
      onPressed: _onPickVideoPressed,
      isFloating: isFloating,
    );
  }
}
