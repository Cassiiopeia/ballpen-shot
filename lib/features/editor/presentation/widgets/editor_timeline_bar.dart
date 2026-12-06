import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_readout.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_timeline_ruler.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 아래 타임라인 띠 (모든 탭 공통): 시간·선 숨기기·접기 > 눈금자 > ±10·±1·재생
/// 접으면 재생 버튼·시간·선 숨기기·펼치기 한 줄만 남음 (작은 화면에서 영상 키우기)
class EditorTimelineBar extends ConsumerStatefulWidget {
  const EditorTimelineBar({super.key, required this.playback});

  final EditorPlayback playback;

  static const String hideTrajectoryLabel = '선 숨기기';
  static const String showTrajectoryLabel = '선 보이기';
  static const String collapseLabel = '타임라인 접기';
  static const String expandLabel = '타임라인 펼치기';

  @override
  ConsumerState<EditorTimelineBar> createState() => _EditorTimelineBarState();
}

class _EditorTimelineBarState extends ConsumerState<EditorTimelineBar> {
  bool _isCollapsed = false;

  EditorPlayback get _playback => widget.playback;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BsColors.surface,
        border: Border(
          top: BorderSide(
            color: BsColors.separatorLine,
            width: BsSizes.borderWidth,
          ),
        ),
      ),
      child: AnimatedSwitcher(
        duration: BsMotion.resolve(context, BsMotion.fast),
        child: Padding(
          key: ValueKey<bool>(_isCollapsed),
          padding: const EdgeInsets.fromLTRB(
            BsSpacing.screenEdge,
            BsSpacing.sm,
            BsSpacing.screenEdge,
            BsSpacing.xs,
          ),
          child: _isCollapsed ? _buildCollapsedRow() : _buildExpanded(),
        ),
      ),
    );
  }

  /// 펼친 상태: 머리 줄 > 눈금자 > 재생 조작
  Widget _buildExpanded() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: EditorPlaybackReadout(playback: _playback)),
            const SizedBox(width: BsSpacing.sm),
            _buildTrajectoryVisibilityButton(),
            _buildCollapseButton(),
          ],
        ),
        _buildRuler(),
        EditorPlaybackControls(playback: _playback),
      ],
    );
  }

  /// 접은 상태: 재생 · 시간 · 선 숨기기 · 펼치기
  Widget _buildCollapsedRow() {
    return Row(
      children: <Widget>[
        EditorPlaybackControls.buildPlayButton(_playback),
        const SizedBox(width: BsSpacing.md),
        Expanded(child: EditorPlaybackReadout(playback: _playback)),
        const SizedBox(width: BsSpacing.sm),
        _buildTrajectoryVisibilityButton(),
        _buildCollapseButton(),
      ],
    );
  }

  /// 선 숨기기·보이기: 숨긴 동안은 흰 주 버튼으로 상태를 드러냄
  Widget _buildTrajectoryVisibilityButton() {
    final bool isTrajectoryVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isTrajectoryVisible),
    );
    return BsPillButton(
      label: isTrajectoryVisible
          ? EditorTimelineBar.hideTrajectoryLabel
          : EditorTimelineBar.showTrajectoryLabel,
      icon: isTrajectoryVisible
          ? Icons.visibility_off_outlined
          : Icons.visibility_outlined,
      isCompact: true,
      isPrimary: !isTrajectoryVisible,
      onPressed: ref.read(editorProvider.notifier).toggleTrajectoryVisibility,
    );
  }

  Widget _buildCollapseButton() {
    return BsIconButton(
      icon: _isCollapsed
          ? Icons.keyboard_arrow_up_rounded
          : Icons.keyboard_arrow_down_rounded,
      semanticLabel: _isCollapsed
          ? EditorTimelineBar.expandLabel
          : EditorTimelineBar.collapseLabel,
      hasBackground: false,
      onPressed: () => setState(() => _isCollapsed = !_isCollapsed),
    );
  }

  /// 눈금자 조그: 끄는 대로 프레임 이동, 타구(◆)·후보(○)·점(•) 표시
  Widget _buildRuler() {
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: ref.watch(editorProvider),
      autoTrackState: ref.watch(autoTrackProvider),
    );
    List<int> toFrames(List<Duration> times) => <int>[
      for (final Duration time in times) _playback.toFrameIndex(time),
    ];
    return ValueListenableBuilder<Duration>(
      valueListenable: _playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsTimelineRuler(
          frameIndex: _playback.toFrameIndex(position),
          framesPerSecond: _playback.displayFramesPerSecond,
          totalFrameCount: _playback.totalFrameCount,
          onFrameChanged: _playback.seekToFrame,
          emphasisFrames: toFrames(markers.flightTimes),
          emphasisLabels: markers.flightNumberLabels,
          selectedEmphasisIndex: markers.selectedFlightMarkerIndex,
          hintFrames: toFrames(markers.possibleTimes),
          selectedHintIndex: markers.selectedPossibleIndex,
          dotFrames: toFrames(markers.pointTimes),
          selectedDotIndex: markers.selectedPointIndex,
        );
      },
    );
  }
}
