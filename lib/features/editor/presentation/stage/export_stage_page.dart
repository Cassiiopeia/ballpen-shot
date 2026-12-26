import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_batch_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_frame.dart';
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
}) {
  final Route<Object?> sheetRoute = ModalRoute.of(context)!;
  final NavigatorState sheetNavigator = Navigator.of(context);
  final Duration duration = BsMotion.resolve(context, BsMotion.normal);
  unawaited(
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (BuildContext stageContext, _, _) => ExportStagePage(
          readSceneRequest: readSceneRequest,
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
  });

  // 지금 저장하는 영상의 요청 (여러 개 저장은 순번마다 다름)
  final VideoExportRequest Function() readSceneRequest;
  final VoidCallback onClose;

  @override
  ConsumerState<ExportStagePage> createState() => _ExportStagePageState();
}

class _ExportStagePageState extends ConsumerState<ExportStagePage> {
  // 이보다 오래 만들면 기다려 달라는 한 줄
  static const Duration _longExportNoticeDelay = Duration(seconds: 15);

  VideoExportRequest? _sceneRequest;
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) unawaited(_onBackPressed());
      },
      // Material 바탕이 없는 화면이라 글자 기본값을 직접 정함
      child: DefaultTextStyle(
        style: BsTypography.body.copyWith(decoration: TextDecoration.none),
        child: ColoredBox(color: BsColors.background, child: body),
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
      _shownProgress = math.max(_wasBusy ? _shownProgress : 0, progress);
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
    final VideoExportRequest? request = _sceneRequest;
    return ExportStageFrame(
      phaseKey: panel.phaseKey,
      words: panel.words,
      buttons: panel.buttons,
      scene: request == null
          ? const SizedBox.expand()
          : ExportStageScene(
              request: request,
              // 선은 지금 건의 진행률 (숫자는 전체)
              progress: isBusy ? export.progress : _shownProgress,
              isCompleted: isCompleted,
              isFailed: !isBusy && !isCompleted,
            ),
    );
  }

  /// 처음 한 번, 여러 개 저장은 지금 건이 바뀔 때 장면 요청을 다시 읽음
  void _readSceneRequest(VideoExportBatchState batch) {
    // 여러 개 저장은 목록이 생긴 뒤에만 읽을 수 있음
    if (batch.isActive && batch.queue.isEmpty) return;
    final int? itemIndex = batch.isActive ? batch.queue[batch.position] : null;
    final bool isItemChanged = batch.isRunning && itemIndex != _sceneItemIndex;
    if (_sceneRequest != null && !isItemChanged) return;
    // 오래 걸림 안내는 건마다 따로 (앞 건의 시간·권한 창 대기가 넘어오지 않게)
    if (isItemChanged) _resetLongTimer();
    _sceneItemIndex = itemIndex;
    _sceneRequest = widget.readSceneRequest();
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
