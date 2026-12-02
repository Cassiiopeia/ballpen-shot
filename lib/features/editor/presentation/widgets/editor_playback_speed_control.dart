import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 재생 속도 선택: 고를 수 있는 속도 전체를 한 줄에 (0.25x · 0.5x · 1x), 누르면 바로 적용
class EditorPlaybackSpeedControl extends ConsumerWidget {
  const EditorPlaybackSpeedControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double playbackSpeed = ref.watch(
      editorProvider.select((EditorState state) => state.playbackSpeed),
    );
    return BsSegmentedControl<double>(
      options: <BsSegmentOption<double>>[
        for (final double speed in EditorNotifier.playbackSpeeds)
          BsSegmentOption<double>(
            label: TrajectoryStyleOptions.toPlaybackSpeedLabel(speed),
            value: speed,
          ),
      ],
      selectedValue: playbackSpeed,
      onChanged: ref.read(editorProvider.notifier).setPlaybackSpeed,
    );
  }
}
