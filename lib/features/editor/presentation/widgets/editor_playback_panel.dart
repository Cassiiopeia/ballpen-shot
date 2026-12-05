import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_readout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_speed_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_timeline_ruler.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 탭: 큰 시간·프레임·속도 > 눈금자 조그 > 전체 바 > 재생 조작 > 상황별 한 줄
/// 눈금자는 프레임 단위 정밀 이동, 전체 바는 번호 붙은 타구(◆) 눈금 탭으로 타구 선택 + 그 시각 이동, 후보(○) 탭으로 그 장면 이동
class EditorPlaybackPanel extends ConsumerWidget {
  const EditorPlaybackPanel({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: ref.watch(editorProvider),
      autoTrackState: ref.watch(autoTrackProvider),
    );
    return Column(
      children: <Widget>[
        _buildReadoutRow(),
        const SizedBox(height: BsSpacing.xs),
        _buildRuler(markers),
        _buildOverviewBar(ref, markers),
        const SizedBox(height: BsSpacing.xs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.lg),
          child: EditorPlaybackControls(playback: playback),
        ),
        const SizedBox(height: BsSpacing.xs),
        EditorContextRow(playback: playback),
      ],
    );
  }

  /// 큰 시간·프레임 (왼쪽), 속도 선택 (오른쪽)
  Widget _buildReadoutRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: EditorPlaybackReadout(playback: playback),
            ),
          ),
          const SizedBox(width: BsSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: BsSizes.speedControlWidth,
            ),
            child: EditorPlaybackSpeedControl(),
          ),
        ],
      ),
    );
  }

  /// 눈금자 조그: 끄는 대로 프레임 이동, 표시 시각은 프레임 번호로 환산
  Widget _buildRuler(EditorTimelineMarkers markers) {
    return ValueListenableBuilder<Duration>(
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsTimelineRuler(
          frameIndex: playback.toFrameIndex(position),
          framesPerSecond: playback.displayFramesPerSecond,
          totalFrameCount: playback.totalFrameCount,
          onFrameChanged: playback.seekToFrame,
          emphasisFrames: _toFrames(markers.flightTimes),
          emphasisLabels: markers.flightNumberLabels,
          selectedEmphasisIndex: markers.selectedFlightMarkerIndex,
          hintFrames: _toFrames(markers.possibleTimes),
          selectedHintIndex: markers.selectedPossibleIndex,
          dotFrames: _toFrames(markers.pointTimes),
          selectedDotIndex: markers.selectedPointIndex,
        );
      },
    );
  }

  /// 전체 위치 바: 타구 눈금 탭 = 그 시각으로 이동 + 그 타구 선택, 후보 눈금 탭 = 그 장면으로 이동 + 후보 선택
  Widget _buildOverviewBar(WidgetRef ref, EditorTimelineMarkers markers) {
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: ValueListenableBuilder<Duration>(
        valueListenable: playback.position,
        builder: (BuildContext context, Duration position, _) {
          return BsScrubber(
            height: BsSizes.overviewBarHeight,
            value: playback.toProgress(position),
            emphasisMarkers: <double>[
              for (final Duration time in markers.flightTimes)
                playback.toProgress(time),
            ],
            emphasisLabels: markers.flightNumberLabels,
            selectedEmphasisIndex: markers.selectedFlightMarkerIndex,
            onEmphasisMarkerPressed: (int markerIndex) {
              ref
                  .read(editorProvider.notifier)
                  .selectFlight(markers.flightIndices[markerIndex]);
              autoTrackNotifier.selectPossible(null);
            },
            hintMarkers: <double>[
              for (final Duration time in markers.possibleTimes)
                playback.toProgress(time),
            ],
            selectedHintIndex: markers.selectedPossibleIndex,
            onHintMarkerPressed: autoTrackNotifier.selectPossible,
            onChanged: playback.seekToProgress,
          );
        },
      ),
    );
  }

  List<int> _toFrames(List<Duration> times) => <int>[
    for (final Duration time in times) playback.toFrameIndex(time),
  ];
}
