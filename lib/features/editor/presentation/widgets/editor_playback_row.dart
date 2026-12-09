import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_hold_repeat_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 필름·재생 한 줄: 이전 프레임, 재생, 다음 프레임 > 필름(남는 폭) > 속도, 선 숨기기
/// 프레임 버튼은 길게 누르면 연속 이동, 속도는 누를 때마다 1x > 0.5x > 0.25x (프레임 번호는 영상 위 겹침)
class EditorPlaybackRow extends ConsumerWidget {
  const EditorPlaybackRow({
    super.key,
    required this.playback,
    required this.filmStrip,
  });

  final EditorPlayback playback;
  final Widget filmStrip;

  static const String playLabel = '재생';
  static const String pauseLabel = '정지';
  static const String previousFrameLabel = '이전 프레임';
  static const String nextFrameLabel = '다음 프레임';
  static const String hideTrajectoryLabel = '선 숨기기';
  static const String showTrajectoryLabel = '선 보이기';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: BsSizes.scrubStripHeight,
      child: Row(
        children: <Widget>[
          BsHoldRepeatIconButton(
            icon: Icons.chevron_left_rounded,
            semanticLabel: previousFrameLabel,
            onStep: () => playback.stepFrames(-1),
          ),
          _buildPlayButton(),
          BsHoldRepeatIconButton(
            icon: Icons.chevron_right_rounded,
            semanticLabel: nextFrameLabel,
            onStep: () => playback.stepFrames(1),
          ),
          Expanded(child: filmStrip),
          _buildSpeedButton(ref),
          _buildTrajectoryVisibilityButton(ref),
        ],
      ),
    );
  }

  Widget _buildPlayButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return BsIconButton(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          semanticLabel: isPlaying ? pauseLabel : playLabel,
          hasBackground: false,
          onPressed: playback.togglePlayback,
        );
      },
    );
  }

  Widget _buildSpeedButton(WidgetRef ref) {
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
        onPressed: ref.read(editorProvider.notifier).cyclePlaybackSpeed,
      ),
    );
  }

  /// 선 숨기기·보이기: 숨긴 동안은 선택 상태(흰 고리)로 드러냄
  Widget _buildTrajectoryVisibilityButton(WidgetRef ref) {
    final bool isTrajectoryVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isTrajectoryVisible),
    );
    return BsIconButton(
      icon: isTrajectoryVisible
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
      semanticLabel: isTrajectoryVisible
          ? hideTrajectoryLabel
          : showTrajectoryLabel,
      hasBackground: false,
      isSelected: !isTrajectoryVisible,
      onPressed: ref.read(editorProvider.notifier).toggleTrajectoryVisibility,
    );
  }
}
