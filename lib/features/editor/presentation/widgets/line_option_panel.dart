import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 선 패널: 두께, 꼬리, 선 끝 (누를 때마다 다음 값으로 순환)
class LineOptionPanel extends ConsumerWidget {
  const LineOptionPanel({super.key});

  static const String _thicknessLabel = '두께';
  static const String _tailLabel = '꼬리';
  static const String _lineEndLabel = '선 끝';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      double thickness,
      TrajectoryTail tail,
      TrajectoryLineEnd lineEnd,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.style.thickness, state.style.tail, state.style.lineEnd),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionRow(
      children: <Widget>[
        BsOptionTile(
          label: _thicknessLabel,
          valueLabel: TrajectoryStyleOptions.toThicknessLabel(thickness),
          icon: Icons.line_weight_rounded,
          isSelected: false,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              thickness: TrajectoryStyleOptions.nextThickness(style.thickness),
            ),
          ),
        ),
        BsOptionTile(
          label: _tailLabel,
          valueLabel: TrajectoryStyleOptions.toTailLabel(tail),
          icon: Icons.timeline_rounded,
          isSelected: false,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              tail: TrajectoryStyleOptions.nextTail(style.tail),
            ),
          ),
        ),
        BsOptionTile(
          label: _lineEndLabel,
          valueLabel: TrajectoryStyleOptions.toLineEndLabel(lineEnd),
          icon: Icons.mode_edit_outline_rounded,
          isSelected: false,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              lineEnd: TrajectoryStyleOptions.nextLineEnd(style.lineEnd),
            ),
          ),
        ),
      ],
    );
  }
}
