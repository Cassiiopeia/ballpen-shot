import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_free_names.dart';
import 'package:ballpen_shot/presentation/design/components/bs_free_note.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_match.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_default_style_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_option_labels.dart';

/// 프리셋 탭: 큰 미리보기 카드(누르면 스타일 전체 적용) > 세부 조절(두께·꼬리·선 끝) + 기본값 지정
/// 값을 바꾸면 영상 위 궤적에 바로 반영
class PresetOptionPanel extends ConsumerWidget {
  const PresetOptionPanel({super.key, this.canSaveDefaultStyle = true});

  // 저장할 수 없는 환경(웹)이면 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionPanelScroll(
      children: <Widget>[
        _buildPresetCards(context, ref),
        EditorOptionPair(
          first: _buildThicknessField(texts),
          second: _buildTailField(texts),
        ),
        _buildLineEndRow(context, texts),
      ],
    );
  }

  /// 선 끝은 이름을 인라인으로 두어 한 줄, 기본값 버튼은 같은 줄 오른쪽 (큰 글자에서는 아래 줄)
  Widget _buildLineEndRow(BuildContext context, AppLocalizations texts) {
    const Widget defaultButton = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: EditorDefaultStyleButton(),
    );
    if (BsTypography.isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          _buildLineEndField(texts),
          if (canSaveDefaultStyle) ...<Widget>[
            const SizedBox(height: BsSpacing.sm),
            defaultButton,
          ],
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: _buildLineEndField(texts)),
        if (canSaveDefaultStyle) ...<Widget>[
          const SizedBox(width: BsSpacing.md),
          const Flexible(child: defaultButton),
        ],
      ],
    );
  }

  /// 프리셋 카드 가로 한 줄 (무료는 위에 무료 값)
  Widget _buildPresetCards(BuildContext context, WidgetRef ref) {
    final bool hasAllLineStyles = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    final String? selectedPresetId = ref.watch(
      editorProvider.select(
        (EditorState state) => findShownPresetId(
          state.style,
          hasAllLineStyles: hasAllLineStyles,
          pickedPresetId: state.selectedPresetId,
        ),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final Widget picker = TrajectoryPresetPicker(
      selectedPresetId: selectedPresetId,
      hasAllLineStyles: hasAllLineStyles,
      onPicked: editorNotifier.applyPreset,
      onLockedPicked: (TrajectoryPreset preset) => unawaited(
        showLockedStylePreview(
          context,
          ref,
          preview: preset.styleKeepingUserChoices(
            ref.read(editorProvider).style,
          ),
          onUnlocked: () => editorNotifier.applyPreset(preset),
        ),
      ),
    );
    if (hasAllLineStyles) return picker;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        BsFreeNote(TrajectoryFreeNames.preset(AppLocalizations.of(context))),
        const SizedBox(height: BsSpacing.xs),
        picker,
      ],
    );
  }

  Widget _buildThicknessField(AppLocalizations texts) {
    return EditorStyleOptionField<double>(
      label: texts.lineStyleThicknessTitle,
      options: TrajectorySegmentPicker.thicknessOptions(texts),
      valueOf: (TrajectoryStyle style) =>
          TrajectoryStyleOptions.toNearestThicknessStep(style.thickness),
      withValue: (TrajectoryStyle style, double thickness) =>
          style.copyWith(thickness: thickness),
    );
  }

  Widget _buildTailField(AppLocalizations texts) {
    return EditorStyleOptionField<TrajectoryTail>(
      label: texts.lineStyleTailTitle,
      options: TrajectorySegmentPicker.tailOptions(texts),
      valueOf: (TrajectoryStyle style) => style.tail,
      withValue: (TrajectoryStyle style, TrajectoryTail tail) =>
          style.copyWith(tail: tail),
    );
  }

  Widget _buildLineEndField(AppLocalizations texts) {
    return EditorStyleOptionField<TrajectoryLineEnd>(
      label: texts.editorLineEnd,
      isLabelInline: true,
      options: <BsSegmentOption<TrajectoryLineEnd>>[
        for (final TrajectoryLineEnd lineEnd in TrajectoryLineEnd.values)
          BsSegmentOption<TrajectoryLineEnd>(
            label: TrajectoryOptionLabels.toLineEndLabel(texts, lineEnd),
            value: lineEnd,
          ),
      ],
      valueOf: (TrajectoryStyle style) => style.lineEnd,
      withValue: (TrajectoryStyle style, TrajectoryLineEnd lineEnd) =>
          style.copyWith(lineEnd: lineEnd),
    );
  }
}
