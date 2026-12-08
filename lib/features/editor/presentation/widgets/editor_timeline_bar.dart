import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/application/film_thumbnails.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_controls.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_film_strip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_timeline_ruler.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 아래 가장자리 타임라인 (모든 탭 공통, 아래 유리 판 위에 겹침): 타구 줄(상황별) > (펼침) 프레임·눈금자·±1·±10 > 필름 줄
/// 필름 줄 44 (#313): 재생 · 필름(썸네일, 가운데 고정선 + 시각, 타구 구간 띠·요점 점·후보 고리) · 선 숨기기 · 펼치기
/// 타격 순간 고르기 중: 이전 프레임 · 필름 · 다음 프레임 (고르기를 시작하면 재생 멈춤)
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
  static const String previousFrameLabel = '이전 프레임';
  static const String nextFrameLabel = '다음 프레임';

  @override
  ConsumerState<EditorTimelineBar> createState() => _EditorTimelineBarState();
}

class _EditorTimelineBarState extends ConsumerState<EditorTimelineBar> {
  bool _isExpanded = false;

  EditorPlayback get _playback => widget.playback;

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      impactPickProvider.select((ImpactPickState state) => state.isPicking),
      (_, bool isPicking) {
        if (isPicking && _playback.isPlaying.value) _playback.togglePlayback();
      },
    );
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: ref.watch(editorProvider),
      autoTrackState: ref.watch(autoTrackProvider),
    );
    final bool isPicking = ref.watch(
      impactPickProvider.select((ImpactPickState state) => state.isPicking),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          EditorContextRow(playback: _playback),
          if (_isExpanded && !isPicking) _buildExpanded(markers),
          isPicking ? _buildPickingStrip(markers) : _buildScrubStrip(markers),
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
          EditorPlaybackControls(playback: _playback),
        ],
      ),
    );
  }

  /// 고르기 중 필름 줄: 이전 프레임 · 필름 · 다음 프레임
  Widget _buildPickingStrip(EditorTimelineMarkers markers) {
    return SizedBox(
      height: BsSizes.scrubStripHeight,
      child: Row(
        children: <Widget>[
          _buildFrameStepButton(-1),
          Expanded(child: _buildFilmStrip(markers)),
          _buildFrameStepButton(1),
        ],
      ),
    );
  }

  Widget _buildFrameStepButton(int frameCount) {
    return BsIconButton(
      icon: frameCount < 0
          ? Icons.chevron_left_rounded
          : Icons.chevron_right_rounded,
      semanticLabel: frameCount < 0
          ? EditorTimelineBar.previousFrameLabel
          : EditorTimelineBar.nextFrameLabel,
      hasBackground: false,
      onPressed: () => _playback.stepFrames(frameCount),
    );
  }

  /// 필름 줄: 재생 · 필름 · 선 숨기기 · 펼치기
  Widget _buildScrubStrip(EditorTimelineMarkers markers) {
    return SizedBox(
      height: BsSizes.scrubStripHeight,
      child: Row(
        children: <Widget>[
          _buildPlayButton(),
          const SizedBox(width: BsSpacing.xs),
          Expanded(child: _buildFilmStrip(markers)),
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

  /// 필름: 타구 요점 점 누르면 그 타구 선택 + 그 시각, 후보 고리 누르면 그 장면 + 재생 탭(궤적 만들기)
  Widget _buildFilmStrip(EditorTimelineMarkers markers) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    final Duration videoDuration = _playback.videoDuration;
    final String? videoPath = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisVideoPath,
      ),
    );
    final List<Uint8List> thumbnails = videoPath == null
        ? const <Uint8List>[]
        : ref
                  .watch(
                    filmThumbnailsProvider((
                      videoPath: videoPath,
                      videoDuration: videoDuration,
                    )),
                  )
                  .value ??
              const <Uint8List>[];
    return ValueListenableBuilder<Duration>(
      valueListenable: _playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsFilmStrip(
          progress: _playback.toProgress(position),
          cellCount: FilmStripPlan.cellCountFor(videoDuration),
          thumbnails: thumbnails,
          timeLabel: PlaybackTimeFormatter.format(position),
          bands: <(double, double)>[
            for (final (Duration start, Duration end) in markers.flightSpans)
              (_playback.toProgress(start), _playback.toProgress(end)),
          ],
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
