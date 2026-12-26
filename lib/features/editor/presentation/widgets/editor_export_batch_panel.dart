import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_parts.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/export_result_scene.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/recently_deleted_shortcut.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 여러 샷을 하나씩 저장하는 동안과 끝난 뒤의 시트 내용: 장면 하나 + 전체 진행률, 끝나면 저장한 수와 남은 것 저장 (#799)
class EditorExportBatchPanel extends ConsumerWidget {
  const EditorExportBatchPanel({
    super.key,
    required this.lineColor,
    required this.readCardFrameTime,
  });

  final Color lineColor;
  final Duration Function() readCardFrameTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportBatchState batch = ref.watch(videoExportBatchProvider);
    final VideoExportState export = ref.watch(videoExportProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: ExportResultScene(
            // 저장 중에는 묶음 전체가 한 번의 비행, 끝나면 마지막 영상의 결과
            state: batch.isRunning
                ? VideoExportState(
                    status: VideoExportStatus.running,
                    progress: batch.toOverallProgress(export.progress),
                  )
                : export,
            lineColor: lineColor,
            readCardFrameTime: readCardFrameTime,
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        // 큰 글자에서 낱말 중간이 끊기지 않게
        BsHeadline(_titleOf(texts, batch)),
        const SizedBox(height: BsSpacing.lg),
        ExportSteadyBody(
          heightReference: _buildRunningBody(
            context,
            ref,
            const VideoExportBatchState(),
            const VideoExportState(),
          ),
          children: batch.isRunning
              ? _buildRunningBody(context, ref, batch, export)
              : _buildResultBody(context, ref, batch),
        ),
      ],
    );
  }

  static String _titleOf(AppLocalizations texts, VideoExportBatchState batch) {
    if (batch.isRunning) {
      return texts.editorBatchRunning(batch.queue.length, batch.position + 1);
    }
    final int total = batch.items.length;
    // 모두 선이 없어 저장한 것이 없음
    if (total == 0) return texts.editorBatchExcluded(batch.excludedCount);
    if (batch.savedCount == total) return texts.editorBatchSaved(total);
    if (batch.savedCount > 0) {
      return texts.editorBatchPartlySaved(total, batch.savedCount);
    }
    return batch.isStopRequested
        ? texts.editorExportCancelled
        : texts.editorExportFailed;
  }

  /// 전체 진행률 + 담는 중 한 줄 + 취소 (담기가 오래 걸리면 닫기)
  List<Widget> _buildRunningBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportBatchState batch,
    VideoExportState export,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return <Widget>[
      ExportProgressText(batch.toOverallProgress(export.progress)),
      const SizedBox(height: BsSpacing.sm),
      ExportMessageText(
        export.isSavingAfterExport ? texts.editorStageGallery : '',
      ),
      const SizedBox(height: BsSpacing.xl),
      // 중간 건이 오래 걸리면 닫기 대신 취소 (남은 샷이 말없이 버려지지 않게)
      export.isSavingSlow && batch.isSafeToCloseWhileSaving
          ? _buildButton(
              label: texts.commonClose,
              onPressed: () => Navigator.of(context).pop(),
            )
          : _buildButton(
              label: texts.commonCancel,
              onPressed: () => _confirmStop(context, ref),
            ),
    ];
  }

  /// 저장 못 한 것이 있으면 그것만 다시 + 닫기
  List<Widget> _buildResultBody(
    BuildContext context,
    WidgetRef ref,
    VideoExportBatchState batch,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final int remaining = batch.remainingCount;
    return <Widget>[
      if (batch.excludedCount > 0 && batch.items.isNotEmpty) ...<Widget>[
        ExportMessageText(texts.editorBatchExcluded(batch.excludedCount)),
        const SizedBox(height: BsSpacing.sm),
      ],
      if (remaining > 0) ...<Widget>[
        if (ref.read(videoExportProvider.notifier).didRunOutOfStorage)
          const RecentlyDeletedShortcut(
            padding: EdgeInsets.only(bottom: BsSpacing.sm),
          ),
        _buildButton(
          label: batch.hasUnattempted
              ? texts.editorBatchSaveRemaining(remaining)
              : texts.editorBatchRetry(remaining),
          isPrimary: true,
          onPressed: ref.read(videoExportBatchProvider.notifier).saveRemaining,
        ),
        const SizedBox(height: BsSpacing.sm),
      ],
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
  }) => BsPillButton(
    label: label,
    isExpanded: true,
    isPrimary: isPrimary,
    onPressed: onPressed,
  );

  /// 멈춤 확인: 저장한 것은 남고 남은 것만 멈춤
  Future<void> _confirmStop(BuildContext context, WidgetRef ref) async {
    final AppLocalizations texts = AppLocalizations.of(context);
    final VideoExportBatchNotifier notifier = ref.read(
      videoExportBatchProvider.notifier,
    );
    final bool isStopConfirmed = await showBsConfirmDialog(
      context: context,
      title: texts.editorBatchStopQuestion,
      message: texts.editorBatchStopNote,
      confirmLabel: texts.editorStopSaving,
      cancelLabel: texts.editorKeepSaving,
      isDestructive: true,
    );
    if (isStopConfirmed) await notifier.stop();
  }
}
