import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_default_style_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:ballpen_shot/presentation/design/components/bs_edge_fade_scroll.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 프리셋 탭: 큰 미리보기 카드(누르면 스타일 전체 적용) > 세부 조절(두께·꼬리·선 끝) + 기본값 지정
/// 값을 바꾸면 영상 위 궤적에 바로 반영
class PresetOptionPanel extends ConsumerWidget {
  const PresetOptionPanel({super.key, this.canSaveDefaultStyle = true});

  // 저장할 수 없는 환경(웹)이면 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  static const String _thicknessLabel = '두께';
  static const String _tailLabel = '꼬리';
  static const String _lineEndLabel = '선 끝';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EditorOptionPanelScroll(
      children: <Widget>[
        _buildPresetCards(ref),
        EditorOptionPair(
          first: _buildThicknessField(),
          second: _buildTailField(),
        ),
        // 선 끝은 이름을 인라인으로 두어 한 줄, 기본값 버튼은 같은 줄 오른쪽
        Row(
          children: <Widget>[
            Expanded(child: _buildLineEndField()),
            if (canSaveDefaultStyle) ...<Widget>[
              const SizedBox(width: BsSpacing.md),
              const Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: EditorDefaultStyleButton(),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// 프리셋 카드 가로 줄 (선택 고리의 glow가 잘리지 않게 클립 없음)
  Widget _buildPresetCards(WidgetRef ref) {
    final String? selectedPresetId = ref.watch(
      editorProvider.select((EditorState state) => state.selectedPresetId),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return BsEdgeFadeScroll(
      clipBehavior: Clip.none,
      child: Row(
        children: <Widget>[
          for (final TrajectoryPreset preset in trajectoryPresets)
            Padding(
              padding: const EdgeInsets.only(right: BsSpacing.sm),
              child: BsPreviewCard(
                label: preset.name,
                preview: ColoredBox(
                  color: BsColors.background,
                  child: TrajectoryPresetThumbnail(style: preset.style),
                ),
                isSelected: preset.id == selectedPresetId,
                onPressed: () => editorNotifier.applyPreset(preset),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildThicknessField() {
    return EditorStyleOptionField<double>(
      label: _thicknessLabel,
      options: <BsSegmentOption<double>>[
        for (final double step in TrajectoryStyleOptions.thicknessSteps)
          BsSegmentOption<double>(
            label: TrajectoryStyleOptions.toThicknessLabel(step),
            value: step,
          ),
      ],
      valueOf: (TrajectoryStyle style) =>
          TrajectoryStyleOptions.toNearestThicknessStep(style.thickness),
      withValue: (TrajectoryStyle style, double thickness) =>
          style.copyWith(thickness: thickness),
    );
  }

  Widget _buildTailField() {
    return EditorStyleOptionField<TrajectoryTail>(
      label: _tailLabel,
      options: <BsSegmentOption<TrajectoryTail>>[
        for (final TrajectoryTail tail in TrajectoryTail.values)
          BsSegmentOption<TrajectoryTail>(
            label: TrajectoryStyleOptions.toTailLabel(tail),
            value: tail,
          ),
      ],
      valueOf: (TrajectoryStyle style) => style.tail,
      withValue: (TrajectoryStyle style, TrajectoryTail tail) =>
          style.copyWith(tail: tail),
    );
  }

  Widget _buildLineEndField() {
    return EditorStyleOptionField<TrajectoryLineEnd>(
      label: _lineEndLabel,
      isLabelInline: true,
      options: <BsSegmentOption<TrajectoryLineEnd>>[
        for (final TrajectoryLineEnd lineEnd in TrajectoryLineEnd.values)
          BsSegmentOption<TrajectoryLineEnd>(
            label: TrajectoryStyleOptions.toLineEndLabel(lineEnd),
            value: lineEnd,
          ),
      ],
      valueOf: (TrajectoryStyle style) => style.lineEnd,
      withValue: (TrajectoryStyle style, TrajectoryLineEnd lineEnd) =>
          style.copyWith(lineEnd: lineEnd),
    );
  }
}
