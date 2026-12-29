import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_words.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_delivery_actions.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/recently_deleted_shortcut.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stop_confirm.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장 화면 아래 내용: 글, 버튼, 상태가 바뀌었는지 알리는 값
typedef ExportStagePanel = ({Widget words, Widget buttons, Object phaseKey});

/// 한 건 저장: 만드는 중(취소) / 담는 중(느리면 백그라운드) / 완료(전달 동작) / 실패·취소(다시 시도)
ExportStagePanel buildExportSinglePanel(
  BuildContext context,
  WidgetRef ref, {
  required VideoExportState export,
  required double progress,
  required bool isLongExport,
  required VoidCallback onClose,
}) {
  final AppLocalizations texts = AppLocalizations.of(context);
  if (export.isBusy || export.status == VideoExportStatus.idle) {
    return (
      phaseKey: VideoExportStatus.running,
      // 갤러리 단계: 다 만든 뒤라 숫자 없이 지금 하는 일만
      words: export.isSavingAfterExport
          ? ExportStageWords(title: texts.editorStageGallery)
          : ExportStageWords(
              title: texts.editorExportRunning,
              message: isLongExport
                  ? texts.editorExportLongNote
                  : _stageLabelOf(texts, export.stage, ref),
              progress: progress,
            ),
      buttons: _buildRunningButton(context, ref, export, onClose),
    );
  }
  if (export.status == VideoExportStatus.completed) {
    return (
      phaseKey: VideoExportStatus.completed,
      words: ExportStageWords(
        isCompletion: true,
        title: export.isSavedToGallery
            ? texts.editorSavedToGallery
            : texts.editorExportCompleted,
      ),
      buttons: EditorExportDeliveryActions(state: export, onClose: onClose),
    );
  }
  final bool isFailed = export.status == VideoExportStatus.failed;
  return (
    phaseKey: export.status,
    words: ExportStageWords(
      title: isFailed ? texts.editorExportFailed : texts.editorExportCancelled,
      message: isFailed
          ? EditorExportTexts.failureMessageOf(texts, export.failureReason)
          : null,
    ),
    buttons: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 저장 공간 부족: 지운 샷을 비워 공간을 만드는 길
        if (ref.read(videoExportProvider.notifier).didRunOutOfStorage)
          const RecentlyDeletedShortcut(
            padding: EdgeInsets.only(bottom: BsSpacing.sm),
          ),
        BsPillButton(
          label: texts.commonRetry,
          isExpanded: true,
          isPrimary: true,
          onPressed: ref.read(videoExportProvider.notifier).retry,
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.commonClose,
          isExpanded: true,
          onPressed: onClose,
        ),
      ],
    ),
  );
}

/// 담는 중에는 멈출 수 없어 자리만 남기고, 오래 걸리면 백그라운드에서 계속
Widget _buildRunningButton(
  BuildContext context,
  WidgetRef ref,
  VideoExportState export,
  VoidCallback onClose,
) {
  final AppLocalizations texts = AppLocalizations.of(context);
  return Visibility(
    visible: !export.isSavingAfterExport || export.isSavingSlow,
    maintainSize: true,
    maintainAnimation: true,
    maintainState: true,
    child: BsPillButton(
      label: export.isSavingAfterExport
          ? texts.editorContinueInBackground
          : texts.commonCancel,
      isExpanded: true,
      onPressed: export.isSavingAfterExport
          ? onClose
          : () => confirmCancelExport(context, ref),
    ),
  );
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

/// 취소 확인: 확인하면 내보내기 중단 (확인하는 동안에도 저장은 진행, 끝나면 창은 스스로 닫힘)
Future<void> confirmCancelExport(BuildContext context, WidgetRef ref) async {
  final AppLocalizations texts = AppLocalizations.of(context);
  final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
  final bool isCancelConfirmed = await confirmStopSaving(
    context,
    ref,
    isSaving: videoExportProvider.select(
      (VideoExportState export) => export.isRunning,
    ),
    title: texts.editorCancelExportQuestion,
  );
  if (isCancelConfirmed) await notifier.cancel();
}
