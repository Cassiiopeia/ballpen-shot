import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_navigator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_controls.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_timeline_ruler.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 아래 가장자리 타임라인 (모든 탭 공통, 판 없이 그늘 위에 겹침): 타구 이동 > (펼침) 프레임·눈금자·±1·±10 > 스크럽 줄
/// 스크럽 줄 44: 재생 · 시간 · 스크러버(타구 요점 점·후보 고리) · 선 숨기기 · 펼치기
class EditorTimelineBar extends ConsumerStatefulWidget {
  const EditorTimelineBar({super.key, required this.playback});

  final EditorPlayback playback;

  static const String hideTrajectoryLabel = '선 숨기기';
  static const String showTrajectoryLabel = '선 보이기';
  static const String collapseLabel = '타임라인 접기';
  static const String expandLabel = '타임라인 펼치기';
  static const String _playLabel = '재생';
  static const String _pauseLabel = '정지';
  static const String _frameLabel = '프레임';

  @override
  ConsumerState<EditorTimelineBar> createState() => _EditorTimelineBarState();
}

class _EditorTimelineBarState extends ConsumerState<EditorTimelineBar> {
  bool _isExpanded = false;

  EditorPlayback get _playback => widget.playback;

  @override
  Widget build(BuildContext context) {
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: ref.watch(editorProvider),
      autoTrackState: ref.watch(autoTrackProvider),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: EditorFlightNavigator(playback: _playback),
          ),
          if (_isExpanded) _buildExpanded(markers),
          _buildScrubStrip(markers),
        ],
      ),
    );
  }

  /// 펼친 부분: 프레임 번호 > 눈금자 조그 > ±10·±1
  Widget _buildExpanded(EditorTimelineMarkers markers) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildPositionText(
            (Duration position) =>
                '${EditorTimelineBar._frameLabel} ${_playback.toFrameIndex(position)}'
                ' / ${_playback.totalFrameCount}'
                ' · ${_playback.displayFramesPerSecond}fps',
            BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
          _buildRuler(markers),
          EditorPlaybackControls(playback: _playback, hasPlayButton: false),
        ],
      ),
    );
  }

  /// 스크럽 줄: 재생 · 시간 · 스크러버 · 선 숨기기 · 펼치기
  Widget _buildScrubStrip(EditorTimelineMarkers markers) {
    return SizedBox(
      height: BsSizes.scrubStripHeight,
      child: Row(
        children: <Widget>[
          _buildPlayButton(),
          _buildPositionText(
            PlaybackTimeFormatter.format,
            BsTypography.label.copyWith(
              fontFeatures: BsTypography.timecode.fontFeatures,
            ),
          ),
          const SizedBox(width: BsSpacing.md),
          Expanded(child: _buildScrubber(markers)),
          const SizedBox(width: BsSpacing.xs),
          _buildTrajectoryVisibilityButton(),
          BsIconButton(
            icon: _isExpanded
                ? Icons.keyboard_arrow_down_rounded
                : Icons.keyboard_arrow_up_rounded,
            semanticLabel: _isExpanded
                ? EditorTimelineBar.collapseLabel
                : EditorTimelineBar.expandLabel,
            hasBackground: false,
            onPressed: () => setState(() => _isExpanded = !_isExpanded),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: _playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return BsIconButton(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          semanticLabel: isPlaying
              ? EditorTimelineBar._pauseLabel
              : EditorTimelineBar._playLabel,
          hasBackground: false,
          onPressed: _playback.togglePlayback,
        );
      },
    );
  }

  Widget _buildPositionText(
    String Function(Duration position) toText,
    TextStyle style,
  ) {
    return ValueListenableBuilder<Duration>(
      valueListenable: _playback.position,
      builder: (BuildContext context, Duration position, _) =>
          Text(toText(position), maxLines: 1, style: style),
    );
  }

  /// 선 숨기기·보이기: 숨긴 동안은 선택 상태(흰 바탕)로 드러냄
  Widget _buildTrajectoryVisibilityButton() {
    final bool isTrajectoryVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isTrajectoryVisible),
    );
    return BsIconButton(
      icon: isTrajectoryVisible
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
      semanticLabel: isTrajectoryVisible
          ? EditorTimelineBar.hideTrajectoryLabel
          : EditorTimelineBar.showTrajectoryLabel,
      hasBackground: false,
      isSelected: !isTrajectoryVisible,
      onPressed: ref.read(editorProvider.notifier).toggleTrajectoryVisibility,
    );
  }

  /// 스크러버: 타구 요점 점 누르면 그 타구 선택 + 그 시각, 후보 고리 누르면 그 장면 + 재생 탭(궤적 만들기)
  Widget _buildScrubber(EditorTimelineMarkers markers) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    return ValueListenableBuilder<Duration>(
      valueListenable: _playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsScrubber(
          value: _playback.toProgress(position),
          markers: <double>[
            for (final Duration time in markers.flightKeyTimes)
              _playback.toProgress(time),
          ],
          onMarkerPressed: (int markerIndex) {
            editorNotifier.selectFlight(
              markers.flightKeyFlightIndices[markerIndex],
            );
            autoTrackNotifier.selectPossible(null);
          },
          hintMarkers: <double>[
            for (final Duration time in markers.possibleTimes)
              _playback.toProgress(time),
          ],
          selectedHintIndex: markers.selectedPossibleIndex,
          onHintMarkerPressed: (int possibleIndex) {
            autoTrackNotifier.selectPossible(possibleIndex);
            editorNotifier.selectTab(EditorTab.playback);
          },
          onChanged: _playback.seekToProgress,
        );
      },
    );
  }

  /// 눈금자 조그: 끄는 대로 프레임 이동, 타구(◆)·후보(○)·점(•) 표시
  Widget _buildRuler(EditorTimelineMarkers markers) {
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
