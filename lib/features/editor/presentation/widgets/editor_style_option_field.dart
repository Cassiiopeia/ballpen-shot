import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 스타일 옵션 한 칸: 값 전체를 한 줄에 보여 주고 누르면 즉시 스타일에 반영 (두께·꼬리·효과 세기·켬끔 등 공통)
class EditorStyleOptionField<T> extends ConsumerWidget {
  const EditorStyleOptionField({
    super.key,
    required this.label,
    required this.options,
    required this.valueOf,
    required this.withValue,
    this.isLabelInline = false,
  });

  /// 켬·끔 선택지 (켬 문구는 바꿀 수 있음)
  static List<BsSegmentOption<bool>> toggleOptions({
    String enabledLabel = TrajectoryStyleOptions.onLabel,
  }) => <BsSegmentOption<bool>>[
    const BsSegmentOption<bool>(
      label: TrajectoryStyleOptions.offLabel,
      value: false,
    ),
    BsSegmentOption<bool>(label: enabledLabel, value: true),
  ];

  /// 효과 세기 선택지 (끔 · 약하게 · 강하게)
  static List<BsSegmentOption<TrajectoryEffectLevel>> effectLevelOptions() =>
      <BsSegmentOption<TrajectoryEffectLevel>>[
        for (final TrajectoryEffectLevel level in TrajectoryEffectLevel.values)
          BsSegmentOption<TrajectoryEffectLevel>(
            label: TrajectoryStyleOptions.toEffectLevelLabel(level),
            value: level,
          ),
      ];

  final String label;
  final bool isLabelInline;
  final List<BsSegmentOption<T>> options;
  // 스타일 > 이 옵션의 현재 값
  final T Function(TrajectoryStyle style) valueOf;
  // (스타일, 새 값) > 값을 바꾼 스타일
  final TrajectoryStyle Function(TrajectoryStyle style, T value) withValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final T selectedValue = ref.watch(
      editorProvider.select((EditorState state) => valueOf(state.style)),
    );
    return EditorOptionField(
      label: label,
      isLabelInline: isLabelInline,
      child: BsSegmentedControl<T>(
        options: options,
        selectedValue: selectedValue,
        onChanged: (T nextValue) => ref
            .read(editorProvider.notifier)
            .updateStyle(
              (TrajectoryStyle style) => withValue(style, nextValue),
            ),
      ),
    );
  }
}
