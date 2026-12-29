import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/app_update/presentation/widgets/app_update_host.dart';
import 'package:ballpen_shot/features/home/presentation/home_video_import_flow.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_job_leading.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/remaining_analysis_counter.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_settings_button.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_queue_sheet.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_job_images.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/presentation/export/shot_batch_export_launcher.dart';
import 'package:ballpen_shot/features/editor/presentation/export/shot_video_export_launcher.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_outside_app_host.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_analysis_card.dart';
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

class _HomePageState extends ConsumerState<HomePage>
    with HomeVideoImportFlow<HomePage> {
  static const ShotLibraryService _libraryService = ShotLibraryService();

  @override
  void initState() {
    super.initState();
    ref.read(adCoordinatorProvider.notifier).scheduleWarmUp();
    // 지난 구매·환불을 반영하고 구매 결과 스트림을 열어 둠
    unawaited(ref.read(proPurchaseProvider.notifier).syncOwnership());
    // 지난 실행이 가져오는 중에 끊겼으면 빠진 영상 수를 한 번 안내
    unawaited(ref.read(videoImportProvider.notifier).restoreInterruptedRun());
  }

  @override
  SwingVideoPicker get videoPicker => widget.videoPicker;

  @override
  /// 되돌리기 기간 중인 삭제를 지금 실행 (알림이 가려지는 화면 이동)
  void commitPendingDeletion() {
    ref.read(shotDeletionProvider.notifier).commitPendingDeletion();
  }

  @override
  BackgroundAnalysisCoordinator get analysisCoordinator =>
      ref.read(backgroundAnalysisCoordinatorProvider);

  /// 소개 마지막 버튼: 소개 끝냄 저장 > 영상 고르기 (권한은 고르기에서 처음 물음)
  Future<void> _onIntroFinished() async {
    await ref.read(introGateProvider.notifier).finish();
    if (mounted) await onPickVideoPressed();
  }

  /// 멈춘 샷 이어 분석: 하루 수를 돌려받은 샷은 남은 분석 수 안에서
  Future<void> _resumePausedShot(String shotId) async {
    if (!await confirmRefind(context, ref, shotId) || !mounted) return;
    await analysisCoordinator.resumePausedShot(shotId);
  }

  /// 샷 열기: 예전 HDR 영상 SDR 교체(원본 보존) > 저장된 영상 사본 초기화 > 이어서 편집 (거듭 꺼져 멈춘 샷은 열지 않고 이어서 분석)
  Future<void> _onShotPressed(Shot shot) {
    if (shot.analysis?.isPausedByInterruptions ?? false) {
      return _resumePausedShot(shot.id);
    }
    final String? videoFilePath = _resolveVideoFilePath(shot);
    return openEditor(
      openVideo: () async {
        if (videoFilePath == null) return const SwingVideoPickResult.failed();
        final ShotLibraryNotifier notifier = ref.read(
          shotLibraryProvider.notifier,
        );
        await notifier.convertStoredVideoToSdrIfHdr(shot.id);
        return widget.videoPicker.openVideoFile(videoFilePath);
      },
      createSession: (_) async => createShotSession(shot),
    );
  }

  /// 여러 샷 저장 (join: 한 영상으로, 아니면 하나씩): 영상 하나라도 못 읽으면 오류 한 줄
  Future<void> _onShotsSavePressed(
    List<Shot> shots, {
    bool isJoin = false,
  }) async {
    if (!isJoin && shots.length == 1) return _onExportShotPressed(shots.single);
    commitPendingDeletion();
    final bool isOpened =
        await (isJoin ? showShotJoinExportSheet : showShotBatchExportSheet)(
          context,
          ref,
          shots: shots,
          resolveVideoFilePath: _resolveVideoFilePath,
        );
    if (mounted) setState(() => hasOpenFailed = !isOpened);
  }

  /// 보관함 영상 저장: 예약된 삭제 실행 > 저장된 영상 정보 읽기 > 편집 화면과 같은 저장 시트 (저장된 궤적으로 합성, 읽기 실패 시 오류 한 줄)
  Future<void> _onExportShotPressed(Shot shot) async {
    final String? videoFilePath = _resolveVideoFilePath(shot);
    if (isOpeningVideo) return;
    commitPendingDeletion();
    // 저장 위치를 모르는 샷은 열기 실패 안내
    setState(() => hasOpenFailed = videoFilePath == null);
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
      if (mounted) setState(() => hasOpenFailed = true);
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
      onSavedToGallery: toGallerySaveRecorder(ref, shot.id),
    );
    if (mounted) {
      await ref.read(adCoordinatorProvider.notifier).showReturnAdIfPending();
    }
  }

  String? _resolveVideoFilePath(Shot shot) =>
      _readLibrary()?.resolveFilePath(shot.videoRelativePath);

  @override
  /// 저장된 샷 편집 대상: 그 샷의 화면 밖 분석을 따라가는 연결 포함
  EditorSession createShotSession(Shot shot) => EditorSession.savedShot(
    shot,
    savedVideoPath: _resolveVideoFilePath(shot),
    analysisLink: analysisCoordinator.createEditorLink(shot.id),
  );

  /// 분석 목록에서 작업 열기: 샷이면 그 샷 편집, 샷이 없으면(끝난 작업) 결과를 편집기로 넘겨 다시 분석하지 않음
  Future<void> _onJobPressed(AnalysisJob job) {
    final Shot? shot = _findJobShot(job);
    if (shot != null) return _onShotPressed(shot);
    return openEditor(
      openVideo: () => widget.videoPicker.openVideoFile(job.videoPath),
      createSession: (SwingVideoPickResult pickResult) =>
          createNewVideoSession(job.videoPath, finishedJob: job),
    );
  }

  @override
  /// 샷 없는 새 편집 대상: 기본 스타일, 설정의 좌우 반전
  Future<EditorSession> createNewVideoSession(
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
        ? analysisCoordinator.reanalyzeShot(accepted.single)
        : analysisCoordinator.reanalyzeShots(accepted));
  }

  /// 분석 목록에서 대기·분석 중인 작업 취소: 샷이면 분석 기록도 지움
  void _onCancelJobPressed(AnalysisJob job) {
    final String? shotId = job.shotId;
    if (shotId != null) {
      analysisCoordinator.cancelAnalysis(shotId);
      return;
    }
    ref.read(analysisQueueProvider.notifier).cancel(job.id);
  }

  Shot? _findJobShot(AnalysisJob job) {
    final String? shotId = job.shotId;
    return shotId == null ? null : _readLibrary()?.findShot(shotId);
  }

  /// 분석 카드 누름: 예약된 삭제 실행 > 목록 시트 (샷이면 샷 이름·그림, 아니면 파일 이름·영상 아이콘)
  Future<void> _onAnalysisCardPressed() {
    commitPendingDeletion();
    final AppLocalizations texts = AppLocalizations.of(context);
    return showAnalysisQueueSheet(
      context,
      AnalysisJobRowSource(
        buildPreview: _jobImages.buildPreview,
        readTitle: (AnalysisJob job) => readAnalysisJobTitle(
          texts,
          job,
          shot: _findJobShot(job),
          libraryShots: _readLibrary()?.shots,
        ),
        buildLeading: _jobImages.buildLeading,
        onOpenPressed: _onJobPressed,
        onRetryPressed: _onRetryJobPressed,
        onCancelPressed: _onCancelJobPressed,
        readBackgroundLine: () => readAnalysisBackgroundLine(texts, ref),
      ),
    );
  }

  HomeJobImages get _jobImages => HomeJobImages(
    findShot: _findJobShot,
    resolveFilePath: (String? path) => _readLibrary()?.resolveFilePath(path),
  );

  Widget _buildAnalysisCard() => HomeAnalysisCard(
    buildThumbnail: _jobImages.buildLeading,
    onPressed: _onAnalysisCardPressed,
    onRetryPressed: _onRetryJobPressed,
  );

  /// 저장할 수 없는 환경(웹)에서는 보관함을 읽지 않음
  ShotLibraryState? _readLibrary() {
    if (!ref.read(isShotLibrarySupportedProvider)) return null;
    return ref.read(shotLibraryProvider).value;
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
    return AnalysisOutsideAppHost(
      child: SharedVideoHost(
        videoPicker: widget.videoPicker,
        isOpeningVideo: () => isOpeningVideo,
        onOpenRequested: onSharedVideosReceived,
        child: AppUpdateHost(
          // 첫 실행 소개와 보관함 읽는 중에는 확인하지 않음
          isEnabled:
              homeBody == _HomeBody.start || homeBody == _HomeBody.library,
          child: Scaffold(
            body: ShotDeletionToastLayer(
              onResaveShotsPressed: _onShotsSavePressed,
              onNoticeActionPressed: _onExportShotPressed,
              child: _buildBody(homeBody),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(_HomeBody homeBody) {
    return AnimatedSwitcher(
      // 소개를 드나들 때는 교차 없이 바로 바꿈 (두 화면의 글자가 겹쳐 뭉개짐)
      key: ValueKey<bool>(homeBody == _HomeBody.intro),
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
            analysisCard: _buildAnalysisCard(),
            pickVideoAction: _buildPickVideoAction(isFloating: false),
            topTrailing: _buildSettingsButton(),
            topLeading: const RemainingAnalysisCounter(),
          ),
          _HomeBody.library => ShotLibraryView(
            onShotPressed: _onShotPressed,
            onExportShotPressed: _onExportShotPressed,
            onJoinShotsPressed: (List<Shot> shots) =>
                _onShotsSavePressed(shots, isJoin: true),
            onResaveShotsPressed: _onShotsSavePressed,
            analysisCard: _buildAnalysisCard(),
            filterTrailing: const RemainingAnalysisCounter(),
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
      HomeSettingsButton(onBeforeOpen: commitPendingDeletion);

  Widget _buildPickVideoAction({required bool isFloating}) {
    return HomePickVideoAction(
      // 가져오는 중 표시는 분석 카드 자리가 맡음 (같은 말을 두 번 하지 않음)
      isOpeningVideo:
          isOpeningVideo && !ref.watch(videoImportProvider).isRunning,
      hasOpenFailed: hasOpenFailed,
      hasSaveFailed: hasRangeSaveFailed,
      skippedVideoCount: skippedVideoCount,
      onPressed: onPickVideoPressed,
      isFloating: isFloating,
    );
  }
}
