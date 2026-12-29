import 'dart:async';

import 'package:ballpen_shot/features/app_update/presentation/hold_new_video_for_update.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/presentation/new_video_gate.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/shared_video_batch.dart';
import 'package:ballpen_shot/features/home/application/shared_video_delivery.dart';
import 'package:ballpen_shot/features/home/application/shared_video_inbox.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/shared_video_status_layer.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 공유 받기 연결 (#332): 영상함 감시 > 복사 진행 표시 > 지금 화면에 맞게 열기·보관함에 담기
/// 홈 화면 바로 아래에 두어 홈이 맨 앞인지 판정
class SharedVideoHost extends ConsumerStatefulWidget {
  const SharedVideoHost({
    super.key,
    required this.videoPicker,
    required this.isOpeningVideo,
    required this.onOpenRequested,
    required this.child,
  });

  final SwingVideoPicker videoPicker;
  final bool Function() isOpeningVideo;
  // 홈의 새 영상 가져오기 흐름 (편집 화면이 닫힐 때 끝남)
  final Future<void> Function(List<String> videoPaths) onOpenRequested;
  final Widget child;

  @override
  ConsumerState<SharedVideoHost> createState() => _SharedVideoHostState();
}

class _SharedVideoHostState extends ConsumerState<SharedVideoHost> {
  static const String _logTag = 'shared video';
  // 안내 한 줄이 보이는 시간
  static const Duration _messageDuration = Duration(seconds: 4);

  final ValueNotifier<SharedVideoStatus> _status =
      ValueNotifier<SharedVideoStatus>((
        isCopying: false,
        copyPercent: null,
        message: null,
      ));
  StreamSubscription<void>? _changeSubscription;
  OverlayEntry? _statusEntry;
  Timer? _messageTimer;

  @override
  void initState() {
    super.initState();
    if (!ref.read(isSharedVideoSupportedProvider)) return;
    final SharedVideoInbox inbox = ref.read(sharedVideoInboxProvider);
    _changeSubscription = inbox.changes.listen((_) => _readInbox());
    // 공유로 처음 켜진 경우 (Overlay 가 준비된 첫 프레임 뒤)
    WidgetsBinding.instance.addPostFrameCallback((_) => _readInbox());
  }

  @override
  void dispose() {
    _changeSubscription?.cancel();
    _messageTimer?.cancel();
    _statusEntry?.remove();
    _statusEntry?.dispose();
    _status.dispose();
    super.dispose();
  }

  Future<void> _readInbox() async {
    if (!mounted) return;
    final SharedVideoInboxState inboxState = await ref
        .read(sharedVideoInboxProvider)
        .takeState();
    if (!mounted) return;
    _showStatus(
      isCopying: inboxState.isCopying,
      copyPercent: inboxState.copyPercent,
      message: _status.value.message,
    );
    for (final SharedVideoBatch batch in inboxState.batches) {
      await _deliver(batch);
    }
  }

  /// 안내 표시 > 처음 안내·보관함 준비 대기 > (필수 업데이트면 멈춤) > 열기 또는 보관함에 담기
  Future<void> _deliver(SharedVideoBatch batch) async {
    AppLogger.info(
      _logTag,
      'received : videos=${batch.videoPaths.length}'
      ' rejected=${batch.rejectedCount} failed=${batch.failedCount}',
    );
    final SharedVideoProblem? problem = batch.problem;
    if (problem != null) {
      _showMessage(_toProblemMessage(AppLocalizations.of(context), problem));
    }
    if (batch.videoPaths.isEmpty) return;
    await _waitUntilReady();
    if (!mounted) return;
    if (holdNewVideoForUpdate(ref)) {
      // 원본은 갤러리에 남아 있어 임시 사본만 지움
      await deleteUnanalyzedVideos(batch.videoPaths);
      return;
    }
    final bool isHomeInFront = ModalRoute.of(context)?.isCurrent ?? true;
    final SharedVideoDelivery delivery = SharedVideoDelivery.resolve(
      isHomeInFront: isHomeInFront,
      isOpeningVideo: widget.isOpeningVideo(),
      hasUnsavedEdit:
          !isHomeInFront && ref.read(editorProvider).hasUnsavedChanges,
      // 담는 중·묶음 저장 중에 화면을 닫으면 남은 저장이 멈춤
      isExportRunning:
          ref.read(videoExportProvider).isBusy ||
          ref.read(videoExportBatchProvider).isRunning,
    );
    AppLogger.info(_logTag, 'delivery : ${delivery.name}');
    if (delivery == SharedVideoDelivery.addToLibrary) {
      // 하던 화면 위에서 물음 (남은 분석 수, 합친 길이)
      final List<String> videoPaths = await confirmNewVideoBatch(
        context,
        ref,
        batch.videoPaths,
        readVideoDuration: widget.videoPicker.readVideoDuration,
      );
      if (!mounted || videoPaths.isEmpty) return;
      _showMessage(AppLocalizations.of(context).homeSharedAdded);
      await ref
          .read(backgroundAnalysisCoordinatorProvider)
          .importVideos(
            videoPaths,
            readVideoAspectRatio: widget.videoPicker.readVideoAspectRatio,
          );
      return;
    }
    if (delivery == SharedVideoDelivery.closeScreensThenOpen) {
      Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
      // 닫히는 편집 화면이 정리된 뒤 새 편집 대상 지정
      await Future<void>.delayed(BsMotion.slow);
      if (!mounted) return;
    }
    unawaited(widget.onOpenRequested(batch.videoPaths));
  }

  /// 가져오지 못한 사유 > 안내 한 줄
  static String _toProblemMessage(
    AppLocalizations texts,
    SharedVideoProblem problem,
  ) => switch (problem) {
    SharedVideoProblem.rejected => texts.homeSharedRejected,
    SharedVideoProblem.failed => texts.homeSharedFailed,
    SharedVideoProblem.partlyMissed => texts.homeSharedPartlyMissed,
  };

  /// 켠 직후: 보관함을 읽은 뒤 (읽기 전에는 샷을 만들 수 없음)
  Future<void> _waitUntilReady() async {
    if (!mounted || !ref.read(isShotLibrarySupportedProvider)) return;
    try {
      await ref.read(shotLibraryProvider.future);
    } catch (error) {
      // 보관함 없이도 새 영상 편집은 가능
      AppLogger.warning(_logTag, 'library not ready', error: error);
    }
  }

  void _showMessage(String message) {
    _messageTimer?.cancel();
    _showStatus(
      isCopying: _status.value.isCopying,
      copyPercent: _status.value.copyPercent,
      message: message,
    );
    _messageTimer = Timer(_messageDuration, () {
      _showStatus(
        isCopying: _status.value.isCopying,
        copyPercent: _status.value.copyPercent,
        message: null,
      );
    });
  }

  void _showStatus({
    required bool isCopying,
    required int? copyPercent,
    required String? message,
  }) {
    if (!mounted) return;
    _status.value = (
      isCopying: isCopying,
      copyPercent: copyPercent,
      message: message,
    );
    if (_statusEntry != null || (!isCopying && message == null)) return;
    final OverlayEntry statusEntry = OverlayEntry(
      builder: (BuildContext context) => IgnorePointer(
        child: ValueListenableBuilder<SharedVideoStatus>(
          valueListenable: _status,
          builder: (_, SharedVideoStatus status, _) =>
              SharedVideoStatusLayer(status: status),
        ),
      ),
    );
    _statusEntry = statusEntry;
    Overlay.of(context, rootOverlay: true).insert(statusEntry);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
