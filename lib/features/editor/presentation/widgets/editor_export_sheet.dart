import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_batch_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_collapsed_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_parts.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_delivery_actions.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/export_result_scene.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/detached_save_notice.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_drag_lock.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 저장 시트 표시: 옵션 고르기 > 진행 > 결과를 한 시트에서 이어서 보여 줌, 닫힐 때 내보낸 영상 정리
/// 아래로 끌기·바깥 탭으로 닫힘. 만드는 중에는 닫히지 않고 취소 확인 후에만 멈춤
Future<void> showEditorExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required int sourceVideoBytes,
  required int sourceShortSidePixels,
  required VoidCallback onSavePressed,
  required Duration Function()? readSavedDuration,
  required Duration Function() readCardFrameTime,
  required Color lineColor,
  ValueNotifier<bool>? mirrorChoice,
  String? title,
  bool isProRequired = false,
  bool isBatch = false,
  String? savedVideoNote,
}) async {
  final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
  final VideoExportBatchNotifier batchNotifier = ref.read(
    videoExportBatchProvider.notifier,
  );
  await showBsBottomSheet<void>(
    context: context,
    // 만드는 중에는 끌어 닫기 잠금
    wrapFrame: (Widget frame) => Consumer(
      child: frame,
      builder: (BuildContext context, WidgetRef ref, Widget? child) =>
          BsSheetDragLock(
            isLocked: ref.watch(exportDismissLockProvider),
            child: child!,
          ),
    ),
    builder: (BuildContext sheetContext) => EditorExportSheet(
      sourceVideoBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      onSavePressed: onSavePressed,
      readSavedDuration: readSavedDuration,
      readCardFrameTime: readCardFrameTime,
      lineColor: lineColor,
      mirrorChoice: mirrorChoice,
      title: title,
      isProRequired: isProRequired,
      isBatch: isBatch,
      savedVideoNote: savedVideoNote,
    ),
  );
  // 담는 중에 닫았으면 결과를 아래 화면에 알림 (화면이 바뀌어도 남는 최상위 겹침)
  final Future<VideoExportDeliveryNotice>? pendingAutoSave =
      notifier.pendingAutoSave;
  if (pendingAutoSave != null && context.mounted) {
    // 오래 걸린 건을 두고 닫았으면 결과 화면 대신 저장하지 않은 수(실패·남음·제외)도 함께
    final VideoExportBatchState batch = ref.read(videoExportBatchProvider);
    unawaited(
      showDetachedSaveNotice(
        context,
        pendingAutoSave,
        unsavedCount: batch.isRunning ? batch.unsavedCountBesidesCurrent : 0,
      ),
    );
  }
  await batchNotifier.clear();
  await notifier.reset();
}

/// 영상 저장 시트 내용: 옵션(예상 크기 + 갤러리에 저장·공유하기) / 만드는 중(장면·진행률·취소) / 완료(남은 전달 동작) / 실패·취소(다시 시도)
class EditorExportSheet extends ConsumerWidget {
  const EditorExportSheet({
    super.key,
    required this.sourceVideoBytes,
    required this.sourceShortSidePixels,
    required this.onSavePressed,
    required this.readSavedDuration,
    required this.readCardFrameTime,
    required this.lineColor,
    this.mirrorChoice,
    this.title,
    this.isProRequired = false,
    this.isBatch = false,
    this.savedVideoNote,
  });

  // 옵션 화면 제목 (null: 영상 저장)
  final String? title;
  // 타구 이어 저장처럼 PRO 여야 저장하는 경우
  final bool isProRequired;
  // 여러 샷을 하나씩 저장: 공유 없음, 진행·결과 화면이 묶음 기준 (#799)
  final bool isBatch;
  // 여러 개 저장의 버튼 위 한 줄 (null: 없음, 제목 옆에 두면 큰 글자에서 제목이 쪼개짐)
  final String? savedVideoNote;

  // 예상 파일 크기 계산용 원본 영상 크기와 짧은 변
  final int sourceVideoBytes;
  final int sourceShortSidePixels;
  final VoidCallback onSavePressed;
  // 지금 옵션으로 저장하면 나올 영상 길이 (null: 여러 개 저장)
  final Duration Function()? readSavedDuration;
  // 완료 카드에 보일 저장 영상의 시각
  final Duration Function() readCardFrameTime;
  // 저장 장면의 선 색 (사용자가 고른 선)
  final Color lineColor;
  // 보관함에서는 저장된 방향을 그대로 사용
  final ValueNotifier<bool>? mirrorChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportState state = ref.watch(videoExportProvider);
    // 갤러리 저장 권한 거절·제한 > 권한 시트 (편집 화면·보관함 어디서 저장해도 이 시트를 거침)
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
    final bool isLocked = ref.watch(exportDismissLockProvider);
    if (ref.watch(videoExportBatchProvider).isActive) {
      return PopScope(
        canPop: !isLocked,
        child: EditorExportBatchPanel(
          lineColor: lineColor,
          readCardFrameTime: readCardFrameTime,
        ),
      );
    }
    // 옵션 상태는 다른 시트와 같은 머리 아래 간격, 장면·큰 말 상태는 넓게
    final double headerBottomGap = state.status == VideoExportStatus.idle
        ? BsSpacing.md
        : BsSpacing.lg;
    return PopScope(
      // 만드는 중에는 뒤로 가기로 닫히지 않음 (취소 버튼으로만 멈춤)
      canPop: !isLocked,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ..._buildHeader(context, ref, state),
          SizedBox(height: headerBottomGap),
          if (state.status == VideoExportStatus.idle)
            ..._buildBody(context, ref, state)
          else
            _buildSteadyBody(context, ref, state),
        ],
      ),
    );
  }

  /// 옵션: 제목 + 저장 길이·예상 크기 / 그 밖: 장면 + 가운데 제목(갤러리에 담았으면 저장 완료 제목)
  List<Widget> _buildHeader(
    BuildContext context,
    WidgetRef ref,
    VideoExportState state,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final VideoExportStatus status = state.status;
    if (status == VideoExportStatus.idle) {
      return <Widget>[
        BsSheetTitle(
          title ?? texts.commonSaveVideo,
          trailing: _buildSavedEstimate(texts, ref),
        ),
      ];
    }
    return <Widget>[
      // 만드는 중 > 완료가 이어지도록 같은 자리의 장면 하나 (낮은 화면에서는 줄어듦)
      Flexible(
        child: ExportResultScene(
          state: state,
          lineColor: lineColor,
          readCardFrameTime: readCardFrameTime,
        ),
      ),
      const SizedBox(height: BsSpacing.md),
      BsHeadline(
        state.isSavingAfterExport
            ? texts.editorExportRunning
            : state.isSavedToGallery
            ? texts.editorSavedToGallery
            : _titleOf(texts, status),
      ),
    ];
  }

  /// 머리 오른쪽: 저장 길이·예상 크기 (여러 개 저장은 없음)
  Widget? _buildSavedEstimate(AppLocalizations texts, WidgetRef ref) {
    final Duration Function()? readSavedDuration = this.readSavedDuration;
    if (readSavedDuration == null) return null;
    return Text(
      '${texts.editorSavedLength} '
      '${PlaybackTimeFormatter.format(readSavedDuration())}\n'
      '${EditorExportTexts.describeEstimatedSize(ref.watch(effectiveVideoExportOptionsProvider), sourceVideoBytes, sourceShortSidePixels)}',
      textAlign: TextAlign.end,
      style: BsTypography.label.copyWith(color: BsColors.textSecondary),
    );
  }

  static String _titleOf(AppLocalizations texts, VideoExportStatus status) =>
      switch (status) {
        VideoExportStatus.completed => texts.editorExportCompleted,
        VideoExportStatus.failed => texts.editorExportFailed,
        VideoExportStatus.cancelled => texts.editorExportCancelled,
        VideoExportStatus.idle => texts.commonSaveVideo,
        VideoExportStatus.running => texts.editorExportRunning,
      };

  List<Widget> _buildBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportState state,
  ) {
    final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
    final AppLocalizations texts = AppLocalizations.of(context);
    if (state.isBusy) return _buildRunningBody(context, ref, state);
    return switch (state.status) {
      VideoExportStatus.idle => _buildOptions(context, ref),
      VideoExportStatus.running => _buildRunningBody(context, ref, state),
      VideoExportStatus.completed => <Widget>[
        EditorExportDeliveryActions(state: state),
      ],
      VideoExportStatus.failed => <Widget>[
        if (EditorExportTexts.failureMessageOf(texts, state.failureReason)
            case final String message)
          ExportMessageText(message),
        const SizedBox(height: BsSpacing.xl),
        ..._buildRetryButtons(context, notifier),
      ],
      VideoExportStatus.cancelled => _buildRetryButtons(context, notifier),
    };
  }

  Widget _buildSteadyBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportState state,
  ) => ExportSteadyBody(
    heightReference: _buildRunningBody(context, ref, const VideoExportState()),
    children: _buildBody(context, ref, state),
  );

  /// 진행률 + 단계 + 취소 (담는 중에는 멈출 수 없어 자리만 남기고, 오래 걸리면 닫기)
  List<Widget> _buildRunningBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportState state,
  ) {
    final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
    final AppLocalizations texts = AppLocalizations.of(context);
    return <Widget>[
      ExportProgressText(state.progress),
      const SizedBox(height: BsSpacing.sm),
      ExportMessageText(_stageLabelOf(texts, state.stage, ref)),
      const SizedBox(height: BsSpacing.xl),
      Visibility(
        visible: !state.isSavingAfterExport || state.isSavingSlow,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: state.isSavingAfterExport
            ? _buildButton(
                label: texts.commonClose,
                onPressed: () => Navigator.of(context).pop(),
              )
            : _buildButton(
                label: texts.commonCancel,
                onPressed: () => _confirmCancel(context, notifier),
              ),
      ),
    ];
  }

  /// 접힌 옵션 + 전달 버튼 2개 (누르면 만들고 바로 그 동작)
  List<Widget> _buildOptions(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return <Widget>[
      Flexible(child: EditorExportCollapsedOptions(mirrorChoice: mirrorChoice)),
      const SizedBox(height: BsSpacing.lg),
      if (savedVideoNote case final String note) ...<Widget>[
        ExportMessageText(note),
        const SizedBox(height: BsSpacing.md),
      ],
      _buildButton(
        label: texts.commonSaveToGallery,
        isPrimary: true,
        onPressed: () =>
            _startWith(context, ref, ExportAfterAction.saveToGallery),
      ),
      if (!isBatch) ...<Widget>[
        const SizedBox(height: BsSpacing.sm),
        _buildButton(
          label: texts.commonShare,
          onPressed: () => _startWith(context, ref, ExportAfterAction.share),
        ),
      ],
    ];
  }

  /// 이어 저장은 PRO 확인 먼저 > 고른 전달 동작을 옵션에 담아 내보내기 시작
  Future<void> _startWith(
    BuildContext context,
    WidgetRef ref,
    ExportAfterAction afterAction,
  ) async {
    if (isProRequired && !ref.read(featureAccessProvider).canJoinShots) {
      final bool isBought = await showProOfferSheet(context, ref);
      if (!isBought || !context.mounted) return;
    }
    ref
        .read(videoExportOptionsProvider.notifier)
        .change(
          (VideoExportOptions current) =>
              current.copyWith(afterAction: afterAction),
        );
    onSavePressed();
  }

  String _stageLabelOf(
    AppLocalizations texts,
    VideoExportStage stage,
    WidgetRef ref,
  ) {
    if (stage == VideoExportStage.joining) return texts.editorStageJoin;
    final bool isTrajectoryIncluded = ref
        .read(videoExportOptionsProvider)
        .isTrajectoryIncluded;
    if (!isTrajectoryIncluded) return texts.editorStageEncodeOnly;
    return stage == VideoExportStage.preparingOverlay
        ? texts.editorStageOverlay
        : texts.editorStageEncode;
  }

  /// 다시 시도(강조) + 닫기
  List<Widget> _buildRetryButtons(
    BuildContext context,
    VideoExportNotifier notifier,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return <Widget>[
      _buildButton(
        label: texts.commonRetry,
        isPrimary: true,
        onPressed: notifier.retry,
      ),
      const SizedBox(height: BsSpacing.sm),
      _buildButton(
        label: texts.commonClose,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
  }

  Widget _buildButton({
    required String label,
    required VoidCallback onPressed,
    bool isPrimary = false,
  }) {
    return BsPillButton(
      label: label,
      isExpanded: true,
      isPrimary: isPrimary,
      onPressed: onPressed,
    );
  }

  /// 취소 확인: 확인하면 내보내기 중단 (바깥 탭·계속 만들기는 그대로 진행)
  Future<void> _confirmCancel(
    BuildContext context,
    VideoExportNotifier notifier,
  ) async {
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool isCancelConfirmed = await showBsConfirmDialog(
      context: context,
      title: texts.editorCancelExportQuestion,
      confirmLabel: texts.editorStopSaving,
      cancelLabel: texts.editorKeepSaving,
      isDestructive: true,
    );
    if (isCancelConfirmed) await notifier.cancel();
  }
}
