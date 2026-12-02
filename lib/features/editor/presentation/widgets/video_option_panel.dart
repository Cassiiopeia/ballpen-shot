import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 비디오 패널: 재생 속도(순환), 좌우 반전, 전체 궤적(켬·끔), 다시 분석(자동 감지 가능할 때만)
class VideoOptionPanel extends ConsumerWidget {
  const VideoOptionPanel({super.key});

  static const String _speedLabel = '속도';
  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';
  static const String _reanalyzeLabel = '다시 분석';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      double playbackSpeed,
      bool isMirrored,
      bool isFullPathVisible,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.playbackSpeed, state.isMirrored, state.isFullPathVisible),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final (bool canAnalyze, bool isAnalyzing) = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) =>
            (state.canAnalyze, state.status == AutoTrackStatus.analyzing),
      ),
    );
    return EditorOptionRow(
      children: <Widget>[
        BsOptionTile(
          label: _speedLabel,
          valueLabel: TrajectoryStyleOptions.toPlaybackSpeedLabel(
            playbackSpeed,
          ),
          icon: Icons.speed_rounded,
          isSelected: false,
          onPressed: () => editorNotifier.setPlaybackSpeed(
            TrajectoryStyleOptions.nextPlaybackSpeed(
              playbackSpeed,
              EditorNotifier.playbackSpeeds,
            ),
          ),
        ),
        BsOptionTile(
          label: _mirrorLabel,
          valueLabel: TrajectoryStyleOptions.toToggleLabel(isMirrored),
          icon: Icons.flip_rounded,
          isSelected: isMirrored,
          onPressed: editorNotifier.toggleMirror,
        ),
        BsOptionTile(
          label: _fullPathLabel,
          valueLabel: TrajectoryStyleOptions.toToggleLabel(isFullPathVisible),
          icon: Icons.route_rounded,
          isSelected: isFullPathVisible,
          onPressed: editorNotifier.toggleFullPath,
        ),
        if (canAnalyze)
          BsOptionTile(
            label: _reanalyzeLabel,
            icon: Icons.auto_awesome_rounded,
            isSelected: isAnalyzing,
            onPressed: () {
              if (!isAnalyzing) ref.read(autoTrackProvider.notifier).restart();
            },
          ),
      ],
    );
  }
}
