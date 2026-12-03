import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 저장 시트 표시: 옵션 고르기 > 진행 > 결과를 한 시트에서 이어서 보여 줌, 닫힐 때 내보낸 영상 정리
/// 바깥 탭으로는 닫히지 않고(진행 중 실수 방지), 만드는 중에는 취소 확인 후에만 멈춤
Future<void> showEditorExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required int sourceVideoBytes,
  required int sourceShortSidePixels,
  required VoidCallback onSavePressed,
}) async {
  final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
  await showBsBottomSheet<void>(
    context: context,
    isDismissible: false,
    builder: (BuildContext sheetContext) => EditorExportSheet(
      sourceVideoBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      onSavePressed: onSavePressed,
    ),
  );
  await notifier.reset();
}

/// 영상 저장 시트 내용: 옵션(요약 줄 + 저장) / 만드는 중(단계·진행률·취소) / 완료(보관함 저장·공유) / 실패·취소(다시 시도)
class EditorExportSheet extends ConsumerWidget {
  const EditorExportSheet({
    super.key,
    required this.sourceVideoBytes,
    required this.sourceShortSidePixels,
    required this.onSavePressed,
  });

  // 예상 파일 크기 계산용 원본 영상 크기와 짧은 변
  final int sourceVideoBytes;
  final int sourceShortSidePixels;
  final VoidCallback onSavePressed;

  static const String optionsTitle = BsLabels.saveVideo;
  static const String saveLabel = '저장';
  static const String overlayStageLabel = '1/2 궤적 그림 준비 중';
  static const String encodeStageLabel = '2/2 영상 합성 중';
  static const String encodeOnlyStageLabel = '영상 합성 중';

  static const String runningTitle = '영상을 만들고 있어요';
  static const String completedTitle = '영상이 준비됐어요';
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
    return PopScope(
      // 만드는 중에는 뒤로 가기로 닫히지 않음 (취소 버튼으로만 멈춤)
      canPop: !state.isRunning,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            _titleOf(state.status),
            textAlign: TextAlign.center,
            style: BsTypography.headline,
          ),
          const SizedBox(height: BsSpacing.lg),
          ..._buildBody(context, ref, state),
        ],
      ),
    );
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
        if (state.deliveryNotice != VideoExportDeliveryNotice.none) ...<Widget>[
          _buildMessage(_deliveryNoticeOf(state.deliveryNotice)),
          const SizedBox(height: BsSpacing.lg),
        ],
        _buildButton(
          label: saveToGalleryLabel,
          isPrimary: true,
          onPressed: notifier.saveToGallery,
        ),
        const SizedBox(height: BsSpacing.sm),
        _buildButton(label: shareLabel, onPressed: notifier.share),
        const SizedBox(height: BsSpacing.sm),
        _buildButton(
          label: BsLabels.close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      VideoExportStatus.failed => <Widget>[
        _buildMessage(_failureMessageOf(state.failureReason)),
        const SizedBox(height: BsSpacing.xl),
        ..._buildRetryButtons(context, notifier),
      ],
      VideoExportStatus.cancelled => _buildRetryButtons(context, notifier),
    };
  }

  /// 옵션 칩 줄 + 선택 결과 요약 줄 + 닫기·저장 (옵션이 길면 칩 줄만 스크롤)
  List<Widget> _buildOptions(BuildContext context, WidgetRef ref) {
    final VideoExportOptions options = ref.watch(videoExportOptionsProvider);
    return <Widget>[
      const Flexible(
        child: SingleChildScrollView(child: EditorExportOptionsPanel()),
      ),
      const SizedBox(height: BsSpacing.lg),
      Text(
        describeOptions(options, sourceVideoBytes, sourceShortSidePixels),
        textAlign: TextAlign.center,
        style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
      ),
      const SizedBox(height: BsSpacing.lg),
      Row(
        children: <Widget>[
          Expanded(
            child: BsPillButton(
              label: BsLabels.close,
              isExpanded: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: BsSpacing.sm),
          Expanded(
            child: BsPillButton(
              label: saveLabel,
              isExpanded: true,
              isPrimary: true,
              onPressed: onSavePressed,
            ),
          ),
        ],
      ),
    ];
  }

  String _stageLabelOf(VideoExportStage stage, WidgetRef ref) {
    final bool isTrajectoryIncluded = ref
        .read(videoExportOptionsProvider)
        .isTrajectoryIncluded;
    if (!isTrajectoryIncluded) return encodeOnlyStageLabel;
    return stage == VideoExportStage.preparingOverlay
        ? overlayStageLabel
        : encodeStageLabel;
  }

  /// 옵션 > 요약 한 줄: "1080p · 궤적 입힌 영상 · 재생에 맞춰 그려짐 · 0.5배 · 갤러리 저장 · 약 12.3MB"
  static String describeOptions(
    VideoExportOptions options,
    int sourceVideoBytes,
    int sourceShortSidePixels,
  ) {
    final int estimatedBytes = VideoExportSizeEstimator.estimateBytes(
      sourceBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      options: options,
    );
    return <String>[
      EditorExportOptionsPanel.resolutionLabels[options.resolution]!,
      if (options.isTrajectoryIncluded) ...<String>[
        EditorExportOptionsPanel.trajectoryIncludedLabel,
        EditorExportOptionsPanel.displayLabels[options.trajectoryDisplay]!,
      ] else
        EditorExportOptionsPanel.trajectoryExcludedLabel,
      EditorExportOptionsPanel.speedLabels[options.playbackSpeed]!,
      EditorExportOptionsPanel.afterActionLabels[options.afterAction]!,
      '약 ${_formatBytes(estimatedBytes)}',
    ].join(' · ');
  }

  static String _formatBytes(int bytes) {
    const int bytesPerKilobyte = 1024;
    const int bytesPerMegabyte = bytesPerKilobyte * 1024;
    return bytes >= bytesPerMegabyte
        ? '${(bytes / bytesPerMegabyte).toStringAsFixed(1)}MB'
        : '${(bytes / bytesPerKilobyte).round()}KB';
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
          PercentLabelFormatter.format(progress),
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

  static String _deliveryNoticeOf(VideoExportDeliveryNotice notice) =>
      switch (notice) {
        VideoExportDeliveryNotice.savedToGallery => '갤러리에 저장했어요',
        VideoExportDeliveryNotice.galleryFailed =>
          '갤러리에 저장하지 못했어요. 사진 접근 권한을 확인해 주세요',
        VideoExportDeliveryNotice.shareFailed => '공유하지 못했어요',
        VideoExportDeliveryNotice.none => '',
      };

  /// 실패 사유 > 사용자에게 보이는 안내 (사유별로 해야 할 일을 알림)
  static String _failureMessageOf(FailureReason? reason) => switch (reason) {
    FailureReason.fileAccess => '저장 공간이 부족하거나 영상 파일을 읽을 수 없어요',
    FailureReason.platformCall => '영상 변환 중 오류가 났어요. 잠시 뒤 다시 시도해 주세요',
    FailureReason.timeout => '시간이 너무 오래 걸렸어요. 다시 시도해 주세요',
    FailureReason.invalidState => '이 영상 구간에는 입힐 궤적이 없어요',
    _ => '알 수 없는 오류가 났어요. 다시 시도해 주세요',
  };
}
