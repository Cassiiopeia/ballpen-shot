import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_batch_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_frame.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_review_trigger.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_scene.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_single_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 화면 열기: 저장 시트 위에 전체 화면으로. 끌기·바깥 탭·쓸어 넘기기로 나갈 수 없음
/// sheetRoute: 닫을 때 함께 치울 저장 시트
void pushExportStage(
  BuildContext context, {
  required VideoExportRequest Function() readSceneRequest,
  bool isReviewSkipped = false,
}) {
  final Route<Object?> sheetRoute = ModalRoute.of(context)!;
  final NavigatorState sheetNavigator = Navigator.of(context);
  final Duration duration = BsMotion.resolve(context, BsMotion.normal);
  unawaited(
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        // 첫 장면을 읽는 동안 저장 시트가 비침
        opaque: false,
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (BuildContext stageContext, _, _) => ExportStagePage(
          readSceneRequest: readSceneRequest,
          isReviewSkipped: isReviewSkipped,
          onClose: () {
            final NavigatorState stageNavigator = Navigator.of(stageContext);
            sheetNavigator.removeRoute(sheetRoute);
            stageNavigator.pop();
          },
        ),
        transitionsBuilder: (_, Animation<double> animation, _, Widget child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    ),
  );
}

/// 만드는 중 > 완료·실패·취소를 한 화면에서. 뒤로 가기: 만드는 중이면 취소 확인, 담기가 느리면 백그라운드, 끝났으면 닫기
class ExportStagePage extends ConsumerStatefulWidget {
  const ExportStagePage({
    super.key,
    required this.readSceneRequest,
    required this.onClose,
    this.isReviewSkipped = false,
  });

  // 장면 한 장을 기다리는 상한: 넘으면 검은 바탕에 선만
  static const Duration sceneReadLimit = Duration(seconds: 2);

  // 지금 저장하는 영상의 요청 (여러 개 저장은 순번마다 다름)
  final VideoExportRequest Function() readSceneRequest;
  final VoidCallback onClose;
  // PRO 안내 창을 거친 저장은 별점을 묻지 않음
  final bool isReviewSkipped;

  @override
  ConsumerState<ExportStagePage> createState() => _ExportStagePageState();
}

class _ExportStagePageState extends ConsumerState<ExportStagePage> {
  // 이보다 오래 만들면 기다려 달라는 한 줄
  static const Duration _longExportNoticeDelay = Duration(seconds: 15);

  // 읽기를 시작한 영상 (늦게 끝난 앞 건의 장면은 버림)
  VideoExportRequest? _requestedScene;
  // 화면에 있는 장면: 새 장면이 준비될 때까지 앞 장면을 그대로 둠
  ({VideoExportRequest request, Uint8List? frameBytes})? _scene;
  // 화면에 있는 장면의 선 진행률 (다음 건을 읽는 동안 멈춰 둠)
  double _sceneProgress = 0;
  // 장면을 읽은 여러 개 저장의 건 번호 (items 기준, 다시 저장은 같은 순번이 다른 건일 수 있음)
  int? _sceneItemIndex;
  // 화면의 진행률은 뒤로 가지 않음 (여러 개 저장의 건 사이)
  double _shownProgress = 0;
  bool _wasBusy = false;
  bool _isLongExport = false;
  bool _isClosing = false;
  Timer? _longTimer;
  Widget? _lastBody;

  @override
  void dispose() {
    _longTimer?.cancel();
    super.dispose();
  }

  void _close() {
    if (_isClosing) return;
    _isClosing = true;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoExportState export = ref.watch(videoExportProvider);
    final VideoExportBatchState batch = ref.watch(videoExportBatchProvider);
    // 갤러리 저장 권한 거절·제한 > 권한 시트
    ref.listen<VideoExportDeliveryNotice>(
      videoExportProvider.select(
        (VideoExportState exportState) => exportState.deliveryNotice,
      ),
      (_, VideoExportDeliveryNotice notice) {
        if (notice == VideoExportDeliveryNotice.galleryAccessDenied) {
          PhotoSaveDeniedSheet.show(context, ref);
        }
      },
    );
    // 닫는 동안 상태가 비워져도 마지막 화면 그대로
    final Widget body = _isClosing && _lastBody != null
        ? _lastBody!
        : _buildBody(context, export, batch);
    _lastBody = body;
    final bool isSceneReady = _scene != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) unawaited(_onBackPressed());
      },
      // 첫 장면이 준비될 때까지 투명 (저장 시트가 보인 채로, 검은 화면이 번쩍이지 않게)
      child: IgnorePointer(
        ignoring: !isSceneReady,
        child: AnimatedOpacity(
          opacity: isSceneReady ? 1 : 0,
          duration: BsMotion.resolve(context, BsMotion.normal),
          // Material 바탕이 없는 화면이라 글자 기본값을 직접 정함
          child: DefaultTextStyle(
            style: BsTypography.body.copyWith(decoration: TextDecoration.none),
            child: ColoredBox(color: BsColors.background, child: body),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    VideoExportState export,
    VideoExportBatchState batch,
  ) {
    final bool isBatch = batch.isActive;
    // 저장을 누른 직후의 idle 도 만드는 중
    final bool isBusy = isBatch
        ? batch.isRunning
        : export.isBusy || export.status == VideoExportStatus.idle;
    // 장면 먼저 (건이 바뀌면 오래 걸림 타이머를 비운 뒤 다시 시작)
    _readSceneRequest(batch);
    _trackRunning(isBusy);
    final double progress = isBatch
        ? batch.toOverallProgress(export.progress)
        : export.progress;
    // 실패·취소 화면은 멈춘 자리 그대로, 다시 시작하면 처음부터
    if (isBusy) {
      if (!_wasBusy) {
        _shownProgress = 0;
        _sceneProgress = 0;
      }
      _shownProgress = math.max(_shownProgress, progress);
    }
    _wasBusy = isBusy;
    final ExportStagePanel panel = isBatch
        ? buildExportBatchPanel(
            context,
            ref,
            batch: batch,
            export: export,
            progress: _shownProgress,
            isLongExport: _isLongExport,
            onClose: _close,
          )
        : buildExportSinglePanel(
            context,
            ref,
            export: export,
            progress: _shownProgress,
            isLongExport: _isLongExport,
            onClose: _close,
          );
    final bool isCompleted =
        !isBusy &&
        (isBatch
            ? batch.savedCount > 0
            : export.status == VideoExportStatus.completed);
    // 별점 요청 대상: 갤러리에 담았고 실패한 건이 없는 완료
    final bool isSaved =
        isCompleted &&
        (isBatch ? batch.failedIndexes.isEmpty : export.isSavedToGallery);
    final ExportStageFrame frame = ExportStageFrame(
      phaseKey: panel.phaseKey,
      words: panel.words,
      buttons: panel.buttons,
      scene: _buildScene(
        context,
        progress: isBusy ? export.progress : _shownProgress,
        isBusy: isBusy,
        isCompleted: isCompleted,
      ),
    );
    final VideoExportRequest? sceneRequest = _scene?.request;
    return ExportStageReviewTrigger(
      isSkipped: widget.isReviewSkipped,
      isSaved: isSaved && sceneRequest != null,
      settleDuration: sceneRequest == null || BsMotion.isReduced(context)
          ? Duration.zero
          : exportStageSettleDurationOf(sceneRequest),
      child: frame,
    );
  }

  /// 장면: 건이 바뀌면 앞 장면 위로 새 장면이 그림·배치를 함께 가지고 나타남
  Widget _buildScene(
    BuildContext context, {
    // 지금 건의 진행률 (숫자는 전체)
    required double progress,
    required bool isBusy,
    required bool isCompleted,
  }) {
    final ({VideoExportRequest request, Uint8List? frameBytes})? scene = _scene;
    final bool isCurrentScene =
        scene != null && identical(scene.request, _requestedScene);
    // 건 사이의 초기화(진행률 0)로 선이 줄지 않게 늘어날 때만 반영
    if (isCurrentScene) {
      _sceneProgress = isBusy
          ? math.max(_sceneProgress, progress)
          : _shownProgress;
    }
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      // 앞 장면은 끝까지 불투명 (겹치는 동안 검은 바탕이 비치지 않게)
      switchOutCurve: const Threshold(0),
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        fit: StackFit.expand,
        children: <Widget>[...previous, ?current],
      ),
      child: scene == null
          ? const SizedBox.expand()
          : ExportStageScene(
              key: ObjectKey(scene.request),
              request: scene.request,
              frameBytes: scene.frameBytes,
              progress: _sceneProgress,
              isCompleted: isCurrentScene && isCompleted,
              isFailed: !isBusy && !isCompleted,
            ),
    );
  }

  /// 장면 한 장 읽기 > 그림 풀기 > 요청과 함께 바꿔 끼움
  Future<void> _loadScene(VideoExportRequest request) async {
    final Uint8List? frameBytes = await ref
        .read(videoSceneFrameReaderProvider)
        .readFrame(request.sourceVideoPath, toExportSceneTime(request))
        .timeout(ExportStagePage.sceneReadLimit, onTimeout: () => null);
    // 먼저 풀어 두어야 배치가 바뀌는 순간에 그림이 함께 나옴
    if (frameBytes != null && mounted) {
      await precacheImage(MemoryImage(frameBytes), context);
    }
    if (!mounted || !identical(request, _requestedScene)) return;
    setState(() {
      _scene = (request: request, frameBytes: frameBytes);
      _sceneProgress = 0;
    });
  }

  /// 처음 한 번, 여러 개 저장은 지금 건이 바뀔 때 장면 요청을 다시 읽음
  void _readSceneRequest(VideoExportBatchState batch) {
    // 여러 개 저장은 목록이 생긴 뒤에만 읽을 수 있음
    if (batch.isActive && batch.queue.isEmpty) return;
    final int? itemIndex = batch.isActive ? batch.queue[batch.position] : null;
    final bool isItemChanged = batch.isRunning && itemIndex != _sceneItemIndex;
    if (_requestedScene != null && !isItemChanged) return;
    // 오래 걸림 안내는 건마다 따로 (앞 건의 시간·권한 창 대기가 넘어오지 않게)
    if (isItemChanged) _resetLongTimer();
    _sceneItemIndex = itemIndex;
    final VideoExportRequest request = widget.readSceneRequest();
    _requestedScene = request;
    unawaited(_loadScene(request));
  }

  void _trackRunning(bool isBusy) {
    if (!isBusy) return _resetLongTimer();
    _longTimer ??= Timer(_longExportNoticeDelay, () {
      if (mounted) setState(() => _isLongExport = true);
    });
  }

  void _resetLongTimer() {
    _longTimer?.cancel();
    _longTimer = null;
    _isLongExport = false;
  }

  /// 뒤로 가기: 저장은 멈추지 않고 확인부터
  Future<void> _onBackPressed() async {
    final VideoExportState export = ref.read(videoExportProvider);
    final VideoExportBatchState batch = ref.read(videoExportBatchProvider);
    if (batch.isActive && batch.isRunning) {
      if (export.isSavingSlow && batch.isSafeToCloseWhileSaving) {
        return _close();
      }
      return confirmStopBatchExport(context, ref);
    }
    if (export.isRunning) return confirmCancelExport(context, ref);
    // 담는 중: 오래 걸릴 때만 나감
    if (export.isSavingAfterExport && !export.isSavingSlow) return;
    // 시작은 누르는 즉시 running 이라, 여기의 idle 은 시작이 실패한 것
    _close();
  }
}
