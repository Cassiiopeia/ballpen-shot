import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/export_logo_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_collapsed_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_delivery_actions.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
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
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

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
  String title = EditorExportSheet.optionsTitle,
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
    this.title = optionsTitle,
    this.isProRequired = false,
  });

  // 옵션 화면 제목
  final String title;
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

  static const String optionsTitle = BsLabels.saveVideo;
  static const String savedDurationLabel = '저장 길이';
  static const String overlayStageLabel = '1/2 궤적 그림 준비 중';
  static const String encodeStageLabel = '2/2 영상 합성 중';
  static const String encodeOnlyStageLabel = '영상 합성 중';
  static const String joinStageLabel = '타구를 이어 붙이는 중';

  static const String runningTitle = '영상을 만들고 있어요';
  static const String completedTitle = '영상이 준비됐어요';
  static const String savedTitle = '갤러리에 저장했어요';
  static const String failedTitle = '영상을 만들지 못했어요';
  static const String cancelledTitle = '영상 저장을 취소했어요';
  static const String saveToGalleryLabel = BsLabels.saveToGallery;
  static const String shareLabel = BsLabels.share;
  static const String retryLabel = BsLabels.retry;
  static const String cancelConfirmTitle = '영상 저장을 취소할까요?';
  static const String keepMakingLabel = '계속 저장';
  static const String cancelExportLabel = '저장 취소';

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
          ..._buildHeader(ref, state),
          SizedBox(height: headerBottomGap),
          ..._buildBody(context, ref, state),
        ],
      ),
    );
  }

  /// 옵션: 제목 + 저장 길이·예상 크기 / 결과: 마스코트 + 가운데 제목(갤러리에 담았으면 저장 완료 제목) / 만드는 중: 날아가는 공 + 가운데 제목
  List<Widget> _buildHeader(WidgetRef ref, VideoExportState state) {
    final VideoExportStatus status = state.status;
    if (status == VideoExportStatus.idle) {
      return <Widget>[
        BsSheetTitle(
          title,
          trailing: Text(
            '$savedDurationLabel '
            '${PlaybackTimeFormatter.format(readSavedDuration())}\n'
            '${EditorExportTexts.describeEstimatedSize(ref.watch(videoExportOptionsProvider), sourceVideoBytes, sourceShortSidePixels)}',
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
      BsHeadline(state.isSavedToGallery ? savedTitle : _titleOf(status)),
    ];
  }

  static String _titleOf(VideoExportStatus status) => switch (status) {
    VideoExportStatus.completed => completedTitle,
    VideoExportStatus.failed => failedTitle,
    VideoExportStatus.cancelled => cancelledTitle,
    VideoExportStatus.idle => optionsTitle,
    VideoExportStatus.running => runningTitle,
  };

  List<Widget> _buildBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportState state,
  ) {
    final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
    return switch (state.status) {
      VideoExportStatus.idle => _buildOptions(context, ref),
      VideoExportStatus.running => <Widget>[
        _buildProgress(state.progress),
        const SizedBox(height: BsSpacing.sm),
        _buildMessage(_stageLabelOf(state.stage, ref)),
        const SizedBox(height: BsSpacing.xl),
        _buildButton(
          label: BsLabels.cancel,
          onPressed: () => _confirmCancel(context, notifier),
        ),
      ],
      VideoExportStatus.completed => <Widget>[
        EditorExportDeliveryActions(state: state),
      ],
      VideoExportStatus.failed => <Widget>[
        if (EditorExportTexts.failureMessageOf(state.failureReason)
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
    return <Widget>[
      Flexible(child: EditorExportCollapsedOptions(mirrorChoice: mirrorChoice)),
      const SizedBox(height: BsSpacing.lg),
      _buildButton(
        label: saveToGalleryLabel,
        isPrimary: true,
        onPressed: () =>
            _startWith(context, ref, ExportAfterAction.saveToGallery),
      ),
      const SizedBox(height: BsSpacing.sm),
      _buildButton(
        label: shareLabel,
        onPressed: () => _startWith(context, ref, ExportAfterAction.share),
      ),
    ];
  }

  /// PRO 기능이면 먼저 확인 > 고른 전달 동작을 옵션에 담아 내보내기 시작
  Future<void> _startWith(
    BuildContext context,
    WidgetRef ref,
    ExportAfterAction afterAction,
  ) async {
    // 상품이 없으면 켜 둔 로고는 빼고 저장 (결제 화면으로 막지 않음)
    final bool isUsingPro =
        isProRequired ||
        (ref.read(isProOfferedProvider) &&
            ref.read(exportLogoProvider).isApplied);
    if (isUsingPro && !ref.read(featureAccessProvider).hasProFeatures) {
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

  String _stageLabelOf(VideoExportStage stage, WidgetRef ref) {
    if (stage == VideoExportStage.joining) return joinStageLabel;
    final bool isTrajectoryIncluded = ref
        .read(videoExportOptionsProvider)
        .isTrajectoryIncluded;
    if (!isTrajectoryIncluded) return encodeOnlyStageLabel;
    return stage == VideoExportStage.preparingOverlay
        ? overlayStageLabel
        : encodeStageLabel;
  }

  /// 다시 시도(강조) + 닫기
  List<Widget> _buildRetryButtons(
    BuildContext context,
    VideoExportNotifier notifier,
  ) {
    return <Widget>[
      _buildButton(
        label: retryLabel,
        isPrimary: true,
        onPressed: notifier.retry,
      ),
      const SizedBox(height: BsSpacing.sm),
      _buildButton(
        label: BsLabels.close,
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
    final bool isCancelConfirmed = await showBsConfirmDialog(
      context: context,
      title: cancelConfirmTitle,
      confirmLabel: cancelExportLabel,
      cancelLabel: keepMakingLabel,
      isDestructive: true,
    );
    if (isCancelConfirmed) await notifier.cancel();
  }
}
