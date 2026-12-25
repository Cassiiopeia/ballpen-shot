import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_draft_notifier.dart';
import 'package:ballpen_shot/features/field_feedback/presentation/widgets/field_feedback_moment_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 피드백 보내기 시트 내용 (테스트 빌드 전용): 전체 메모 > 시점 목록·이 시점 추가 > 진행률 > 닫기·보내기
/// 보내는 중에 닫아도 업로드는 계속 (다시 열면 진행률이 보임)
class FieldFeedbackSheet extends ConsumerStatefulWidget {
  const FieldFeedbackSheet({
    super.key,
    required this.playbackPosition,
    required this.readEditorResult,
  });

  // 시트를 연 순간의 재생 위치 ("이 시점 추가" 대상)
  final Duration playbackPosition;
  final AutoTrackResult? Function() readEditorResult;

  static const String title = '피드백 보내기';
  static const String memoHint = '무엇이 이상했나요';
  static const String addMomentLabel = '이 시점 추가';
  static const String sendLabel = '보내기';
  static const String resendLabel = '다시 보내기';
  static const String sendingLabel = '보내는 중';
  static const String sentMessage = '보냈어요';
  static const String failedMessage = '보내지 못했어요';
  static const int memoMinimumLines = 3;
  static const int memoMaximumLines = 6;

  @override
  ConsumerState<FieldFeedbackSheet> createState() => _FieldFeedbackSheetState();
}

class _FieldFeedbackSheetState extends ConsumerState<FieldFeedbackSheet> {
  late final TextEditingController _memoController = TextEditingController(
    text: ref.read(fieldFeedbackDraftProvider).memo,
  );

  @override
  void dispose() {
    _memoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FieldFeedbackDraft draft = ref.watch(fieldFeedbackDraftProvider);
    final FieldFeedbackDraftNotifier notifier = ref.read(
      fieldFeedbackDraftProvider.notifier,
    );
    // 보내는 중·보낸 뒤에는 고칠 수 없음 (보낸 뒤 고친 내용은 보낼 길이 없음)
    final bool isEditable =
        draft.status == FieldFeedbackSendStatus.editing ||
        draft.status == FieldFeedbackSendStatus.failed;
    return Padding(
      // 키보드가 올라오면 입력칸이 가리지 않게
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            FieldFeedbackSheet.title,
            textAlign: TextAlign.center,
            style: BsTypography.headline,
          ),
          const SizedBox(height: BsSpacing.lg),
          Flexible(
            child: SingleChildScrollView(
              child: _buildEditor(draft, notifier, isEditable),
            ),
          ),
          const SizedBox(height: BsSpacing.lg),
          ..._buildStatus(draft),
          _buildActions(draft, notifier),
        ],
      ),
    );
  }

  /// 전체 메모 + 시점 줄들 + 이 시점 추가
  Widget _buildEditor(
    FieldFeedbackDraft draft,
    FieldFeedbackDraftNotifier notifier,
    bool isEditable,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsTextInputField(
          controller: _memoController,
          hint: FieldFeedbackSheet.memoHint,
          minimumLines: FieldFeedbackSheet.memoMinimumLines,
          maximumLines: FieldFeedbackSheet.memoMaximumLines,
          style: BsSurfaceStyle.raised,
          isEnabled: isEditable,
          onChanged: notifier.updateMemo,
        ),
        for (final FieldFeedbackMoment moment in draft.moments) ...<Widget>[
          const SizedBox(height: BsSpacing.sm),
          FieldFeedbackMomentRow(
            key: ValueKey<Duration>(moment.position),
            position: moment.position,
            initialMemo: moment.memo,
            isEnabled: isEditable,
            onMemoChanged: (String memo) =>
                notifier.updateMomentMemo(moment.position, memo),
            onRemovePressed: () => notifier.removeMoment(moment.position),
          ),
        ],
        const SizedBox(height: BsSpacing.md),
        BsPillButton(
          label:
              '${FieldFeedbackSheet.addMomentLabel} '
              '${PlaybackTimeFormatter.format(widget.playbackPosition)}',
          icon: Icons.add_rounded,
          isExpanded: true,
          onPressed: isEditable
              ? () => notifier.addMoment(widget.playbackPosition)
              : null,
        ),
      ],
    );
  }

  /// 보내는 중: 진행 막대·비율, 보냄·실패: 한 줄 결과
  List<Widget> _buildStatus(FieldFeedbackDraft draft) {
    final String? message = switch (draft.status) {
      FieldFeedbackSendStatus.sent => FieldFeedbackSheet.sentMessage,
      FieldFeedbackSendStatus.failed => FieldFeedbackSheet.failedMessage,
      FieldFeedbackSendStatus.editing ||
      FieldFeedbackSendStatus.sending => null,
    };
    if (draft.isSending) {
      return <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: BsLinearProgress(progress: draft.sentFraction)),
            const SizedBox(width: BsSpacing.md),
            Text(
              PercentLabelFormatter.formatProgress(draft.sentFraction),
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: BsSpacing.lg),
      ];
    }
    if (message == null) return const <Widget>[];
    return <Widget>[
      Text(
        message,
        textAlign: TextAlign.center,
        style: BsTypography.body.copyWith(
          color: draft.status == FieldFeedbackSendStatus.failed
              ? BsColors.danger
              : BsColors.textSecondary,
        ),
      ),
      const SizedBox(height: BsSpacing.lg),
    ];
  }

  /// 닫기 + 보내기(실패면 다시 보내기, 보낸 뒤에는 닫기만)
  Widget _buildActions(
    FieldFeedbackDraft draft,
    FieldFeedbackDraftNotifier notifier,
  ) {
    final Widget closeButton = BsPillButton(
      label: AppLocalizations.of(context).commonClose,
      isExpanded: true,
      onPressed: () => Navigator.of(context).pop(),
    );
    if (draft.status == FieldFeedbackSendStatus.sent) return closeButton;
    return Row(
      children: <Widget>[
        Expanded(child: closeButton),
        const SizedBox(width: BsSpacing.sm),
        Expanded(
          child: BsPillButton(
            label: switch (draft.status) {
              FieldFeedbackSendStatus.sending =>
                FieldFeedbackSheet.sendingLabel,
              FieldFeedbackSendStatus.failed => FieldFeedbackSheet.resendLabel,
              _ => FieldFeedbackSheet.sendLabel,
            },
            isExpanded: true,
            isPrimary: true,
            onPressed: draft.isSending
                ? null
                : () => notifier.send(
                    modeName: ref.read(analysisAccuracyModeProvider).name,
                    editorResult: widget.readEditorResult(),
                  ),
          ),
        ),
      ],
    );
  }
}
