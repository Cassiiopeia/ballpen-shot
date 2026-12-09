import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_hold_repeat_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 재생 줄: 프레임 번호 · 이전 프레임, 재생, 다음 프레임(가운데) · 속도 · 선 숨기기
/// 프레임 버튼은 길게 누르면 연속 이동, 속도는 누를 때마다 1x > 0.5x > 0.25x
class EditorPlaybackRow extends ConsumerWidget {
  const EditorPlaybackRow({super.key, required this.playback});

  final EditorPlayback playback;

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
          Expanded(child: _buildFrameNumber()),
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
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Flexible(child: _buildSpeedButton(ref)),
                _buildTrajectoryVisibilityButton(ref),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "48/300" (폭이 모자라면 글자를 줄임)
  Widget _buildFrameNumber() {
    return Padding(
      padding: const EdgeInsets.only(left: BsSpacing.sm),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ValueListenableBuilder<Duration>(
            valueListenable: playback.position,
            builder: (BuildContext context, Duration position, _) => Text(
              '${playback.toFrameIndex(position)}/${playback.totalFrameCount}',
              maxLines: 1,
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
          ),
        ),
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
