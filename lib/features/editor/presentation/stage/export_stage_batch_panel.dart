import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_single_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_words.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stop_confirm.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/recently_deleted_shortcut.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 여러 샷을 하나씩 저장: 전체 진행률 하나, 끝나면 저장한 수와 남은 것 저장
ExportStagePanel buildExportBatchPanel(
  BuildContext context,
  WidgetRef ref, {
  required VideoExportBatchState batch,
  required VideoExportState export,
  required double progress,
  required bool isLongExport,
  required VoidCallback onClose,
}) {
  final AppLocalizations texts = AppLocalizations.of(context);
  if (batch.isRunning) {
    // 중간 건이 오래 걸리면 백그라운드 대신 취소 (남은 샷이 말없이 버려지지 않게)
    final bool canContinueInBackground =
        export.isSavingSlow && batch.isSafeToCloseWhileSaving;
    return (
      phaseKey: VideoExportStatus.running,
      words: ExportStageWords(
        title: _titleOf(texts, batch),
        message: export.isSavingAfterExport
            ? texts.editorStageGallery
            : isLongExport
            ? texts.editorExportLongNote
            : null,
        progress: progress,
      ),
      buttons: BsPillButton(
        label: canContinueInBackground
            ? texts.editorContinueInBackground
            : texts.commonCancel,
        isExpanded: true,
        onPressed: canContinueInBackground
            ? onClose
            : () => confirmStopBatchExport(context, ref),
      ),
    );
  }
  final int remaining = batch.remainingCount;
  return (
    phaseKey: VideoExportStatus.completed,
    words: ExportStageWords(
      isCompletion: true,
      title: _titleOf(texts, batch),
      message: batch.excludedCount > 0 && batch.items.isNotEmpty
          ? texts.editorBatchExcluded(batch.excludedCount)
          : null,
    ),
    // 저장 못 한 것이 있으면 그것만 다시 + 닫기
    buttons: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (remaining > 0) ...<Widget>[
          if (ref.read(videoExportProvider.notifier).didRunOutOfStorage)
            const RecentlyDeletedShortcut(
              padding: EdgeInsets.only(bottom: BsSpacing.sm),
            ),
          BsPillButton(
            label: batch.hasUnattempted
                ? texts.editorBatchSaveRemaining(remaining)
                : texts.editorBatchRetry(remaining),
            isExpanded: true,
            isPrimary: true,
            onPressed: ref
                .read(videoExportBatchProvider.notifier)
                .saveRemaining,
          ),
          const SizedBox(height: BsSpacing.sm),
        ],
        BsPillButton(
          label: texts.commonClose,
          isExpanded: true,
          isTextOnly: true,
          onPressed: onClose,
        ),
      ],
    ),
  );
}

String _titleOf(AppLocalizations texts, VideoExportBatchState batch) {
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

/// 멈춤 확인: 저장한 것은 남고 남은 것만 멈춤 (저장이 끝나면 창은 스스로 닫힘)
Future<void> confirmStopBatchExport(BuildContext context, WidgetRef ref) async {
  final AppLocalizations texts = AppLocalizations.of(context);
  final VideoExportBatchNotifier notifier = ref.read(
    videoExportBatchProvider.notifier,
  );
  final bool isStopConfirmed = await confirmStopSaving(
    context,
    ref,
    isSaving: videoExportBatchProvider.select(
      (VideoExportBatchState batch) => batch.isRunning,
    ),
    title: texts.editorBatchStopQuestion,
    message: texts.editorBatchStopNote,
  );
  if (isStopConfirmed) await notifier.stop();
}
