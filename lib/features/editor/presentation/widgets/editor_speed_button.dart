import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 속도 버튼: 누를 때마다 1x > 0.5x > 0.25x
class EditorSpeedButton extends ConsumerWidget {
  const EditorSpeedButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double playbackSpeed = ref.watch(
      editorProvider.select((EditorState state) => state.playbackSpeed),
    );
    return SizedBox(
      width: BsSizes.playbackSpeedButtonWidth,
      child: BsPillButton(
        label: TrajectoryStyleOptions.toPlaybackSpeedLabel(playbackSpeed),
        isCompact: true,
        isDense: true,
        isExpanded: true,
        shouldShrinkLabel: true,
        isLabelAnimated: true,
        onPressed: ref.read(editorProvider.notifier).cyclePlaybackSpeed,
      ),
    );
  }
}
