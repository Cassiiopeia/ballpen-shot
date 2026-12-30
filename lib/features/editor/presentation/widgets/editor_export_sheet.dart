import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/pro_save_content.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_page.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_collapsed_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_parts.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/detached_save_notice.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/pro_save_sheet.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 저장 시트 표시: 옵션 고르기 > 저장(잠긴 항목이 있으면 먼저 물음) > 전체 저장 화면, 닫힐 때 내보낸 영상 정리
Future<void> showEditorExportSheet(
  BuildContext context,
  WidgetRef ref, {
  required int sourceVideoBytes,
  required int sourceShortSidePixels,
  required VoidCallback onSavePressed,
  required Duration Function()? readSavedDuration,
  required VideoExportRequest Function() readSceneRequest,
  required Set<ProSaveItem> Function() readProItems,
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
    builder: (BuildContext sheetContext) => EditorExportSheet(
      sourceVideoBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      onSavePressed: onSavePressed,
      readSavedDuration: readSavedDuration,
      readSceneRequest: readSceneRequest,
      readProItems: readProItems,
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

/// 영상 저장 시트 내용: 옵션(예상 크기 + 갤러리에 저장·공유하기). 누른 뒤는 저장 화면(ExportStagePage)
class EditorExportSheet extends ConsumerWidget {
  const EditorExportSheet({
    super.key,
    required this.sourceVideoBytes,
    required this.sourceShortSidePixels,
    required this.onSavePressed,
    required this.readSavedDuration,
    required this.readSceneRequest,
    required this.readProItems,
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
  // 저장 화면의 장면에 쓰는 지금 요청
  final VideoExportRequest Function() readSceneRequest;
  // 지금 저장하려는 내용의 잠긴 PRO 항목 (PRO 면 빈 집합)
  final Set<ProSaveItem> Function() readProItems;
  // 보관함에서는 저장된 방향을 그대로 사용
  final ValueNotifier<bool>? mirrorChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BsSheetTitle(
          title ?? AppLocalizations.of(context).commonSaveVideo,
          summary: _describeSavedEstimate(AppLocalizations.of(context), ref),
        ),
        const SizedBox(height: BsSpacing.md),
        ..._buildOptions(context, ref),
      ],
    );
  }

  /// 머리 요약: 저장 길이·예상 크기 (여러 개 저장은 없음)
  String? _describeSavedEstimate(AppLocalizations texts, WidgetRef ref) {
    final Duration Function()? readSavedDuration = this.readSavedDuration;
    if (readSavedDuration == null) return null;
    return '${texts.editorSavedLength} '
        '${PlaybackTimeFormatter.format(readSavedDuration())}\n'
        '${EditorExportTexts.describeEstimatedSize(ref.watch(effectiveVideoExportOptionsProvider), sourceVideoBytes, sourceShortSidePixels)}';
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

  /// 이어 저장은 PRO 확인 먼저 > 잠긴 항목이 있으면 한 번 물음 > 고른 전달 동작을 옵션에 담아 내보내기 시작
  Future<void> _startWith(
    BuildContext context,
    WidgetRef ref,
    ExportAfterAction afterAction,
  ) async {
    if (isProRequired && !ref.read(featureAccessProvider).canJoinShots) {
      final bool isBought = await showProOfferSheet(context, ref);
      if (!isBought || !context.mounted) return;
    }
    // 광고 안내보다 먼저, 저장 한 번에 한 번
    final Set<ProSaveItem> proItems = readProItems();
    if (proItems.isNotEmpty) {
      final ProSaveChoice? choice = await showProSaveSheet(context, proItems);
      if (choice == null || !context.mounted) return;
      if (choice == ProSaveChoice.withPro) {
        final bool isBought = await showProOfferSheet(context, ref);
        if (!isBought || !context.mounted) return;
      }
    }
    ref
        .read(videoExportOptionsProvider.notifier)
        .change(
          (VideoExportOptions current) =>
              current.copyWith(afterAction: afterAction),
        );
    // 광고·권한 창이 저장 화면 위에 뜨도록 화면을 먼저 올림
    pushExportStage(
      context,
      readSceneRequest: readSceneRequest,
      isReviewSkipped: proItems.isNotEmpty,
    );
    onSavePressed();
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
}
