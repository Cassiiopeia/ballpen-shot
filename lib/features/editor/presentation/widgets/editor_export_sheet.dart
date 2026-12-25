import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_collapsed_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_delivery_actions.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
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
  required Duration Function() readSavedDuration,
  ValueNotifier<bool>? mirrorChoice,
  String? title,
  bool isProRequired = false,
}) async {
  final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
  await showBsBottomSheet<void>(
    context: context,
    // 만드는 중에는 끌어 닫기 잠금
    wrapFrame: (Widget frame) => Consumer(
      child: frame,
      builder: (BuildContext context, WidgetRef ref, Widget? child) =>
          BsSheetDragLock(
            isLocked: ref.watch(videoExportProvider).isRunning,
            child: child!,
          ),
    ),
    builder: (BuildContext sheetContext) => EditorExportSheet(
      sourceVideoBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      onSavePressed: onSavePressed,
      readSavedDuration: readSavedDuration,
      mirrorChoice: mirrorChoice,
      title: title,
      isProRequired: isProRequired,
    ),
  );
  await notifier.reset();
}

/// 영상 저장 시트 내용: 옵션(예상 크기 + 갤러리에 저장·공유하기) / 만드는 중(단계·진행률·취소) / 완료(남은 전달 동작) / 실패·취소(다시 시도)
class EditorExportSheet extends ConsumerWidget {
  const EditorExportSheet({
    super.key,
    required this.sourceVideoBytes,
    required this.sourceShortSidePixels,
    required this.onSavePressed,
    required this.readSavedDuration,
    this.mirrorChoice,
    this.title,
    this.isProRequired = false,
  });

  // 옵션 화면 제목 (null: 영상 저장)
  final String? title;
  // 타구 이어 저장처럼 PRO 여야 저장하는 경우
  final bool isProRequired;

  // 예상 파일 크기 계산용 원본 영상 크기와 짧은 변
  final int sourceVideoBytes;
  final int sourceShortSidePixels;
  final VoidCallback onSavePressed;
  // 지금 옵션으로 저장하면 나올 영상 길이
  final Duration Function() readSavedDuration;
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
    // 옵션 상태는 다른 시트와 같은 머리 아래 간격, 마스코트·큰 말 상태는 넓게
    final double headerBottomGap = state.status == VideoExportStatus.idle
        ? BsSpacing.md
        : BsSpacing.lg;
    return PopScope(
      // 만드는 중에는 뒤로 가기로 닫히지 않음 (취소 버튼으로만 멈춤)
      canPop: !state.isRunning,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ..._buildHeader(context, ref, state),
          SizedBox(height: headerBottomGap),
          ..._buildBody(context, ref, state),
        ],
      ),
    );
  }

  /// 옵션: 제목 + 저장 길이·예상 크기 / 결과: 마스코트 + 가운데 제목(갤러리에 담았으면 저장 완료 제목) / 만드는 중: 날아가는 공 + 가운데 제목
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
          trailing: Text(
            '${texts.editorSavedLength} '
            '${PlaybackTimeFormatter.format(readSavedDuration())}\n'
            '${EditorExportTexts.describeEstimatedSize(ref.watch(effectiveVideoExportOptionsProvider), sourceVideoBytes, sourceShortSidePixels)}',
            textAlign: TextAlign.end,
            style: BsTypography.label.copyWith(color: BsColors.textSecondary),
          ),
        ),
      ];
    }
    final BsIllustrationKind? illustration = switch (status) {
      VideoExportStatus.completed => BsIllustrationKind.taskSucceeded,
      VideoExportStatus.failed => BsIllustrationKind.taskFailed,
      // 취소는 실패가 아니라 원본을 그대로 둔 상태
      VideoExportStatus.cancelled => BsIllustrationKind.photoSavePermission,
      // 만드는 동안은 날아가는 공
      VideoExportStatus.running => BsIllustrationKind.homeFlight,
      VideoExportStatus.idle => null,
    };
    return <Widget>[
      if (illustration != null) ...<Widget>[
        // 낮은 화면에서는 그림이 줄어듦
        Flexible(
          child: BsRiseIn(
            key: ValueKey<VideoExportStatus>(status),
            child: BsIllustration(
              kind: illustration,
              size: BsSizes.sheetIllustration,
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.md),
      ],
      BsHeadline(
        state.isSavedToGallery
            ? texts.editorSavedToGallery
            : _titleOf(texts, status),
      ),
    ];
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
    return switch (state.status) {
      VideoExportStatus.idle => _buildOptions(context, ref),
      VideoExportStatus.running => <Widget>[
        _buildProgress(state.progress),
        const SizedBox(height: BsSpacing.sm),
        _buildMessage(_stageLabelOf(texts, state.stage, ref)),
        const SizedBox(height: BsSpacing.xl),
        _buildButton(
          label: texts.commonCancel,
          onPressed: () => _confirmCancel(context, notifier),
        ),
      ],
      VideoExportStatus.completed => <Widget>[
        EditorExportDeliveryActions(state: state),
      ],
      VideoExportStatus.failed => <Widget>[
        if (EditorExportTexts.failureMessageOf(texts, state.failureReason)
            case final String message)
          _buildMessage(message),
        const SizedBox(height: BsSpacing.xl),
        ..._buildRetryButtons(context, notifier),
      ],
      VideoExportStatus.cancelled => _buildRetryButtons(context, notifier),
    };
  }

  /// 접힌 옵션 + 전달 버튼 2개 (누르면 만들고 바로 그 동작)
  List<Widget> _buildOptions(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return <Widget>[
      Flexible(child: EditorExportCollapsedOptions(mirrorChoice: mirrorChoice)),
      const SizedBox(height: BsSpacing.lg),
      _buildButton(
        label: texts.commonSaveToGallery,
        isPrimary: true,
        onPressed: () =>
            _startWith(context, ref, ExportAfterAction.saveToGallery),
      ),
      const SizedBox(height: BsSpacing.sm),
      _buildButton(
        label: texts.commonShare,
        onPressed: () => _startWith(context, ref, ExportAfterAction.share),
      ),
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

  Widget _buildProgress(double progress) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        BsProgressSpinner(progress: progress),
        const SizedBox(width: BsSpacing.md),
        Text(
          PercentLabelFormatter.formatProgress(progress),
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildMessage(String message) {
    return Text(
      message,
      textAlign: TextAlign.center,
      style: BsTypography.body.copyWith(color: BsColors.textSecondary),
    );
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
