import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_speed_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 탭: 전체 위치 바 > 속도 > 상황별 한 줄 (시간·눈금자·프레임 이동은 위 타임라인 띠가 모든 탭에서 맡음)
/// 전체 바는 번호 붙은 타구(◆) 눈금 탭으로 타구 선택 + 그 시각 이동, 후보(○) 탭으로 그 장면 이동
class EditorPlaybackPanel extends ConsumerWidget {
  const EditorPlaybackPanel({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: ref.watch(editorProvider),
      autoTrackState: ref.watch(autoTrackProvider),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BsSpacing.md),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BsSpacing.screenEdge,
            ),
            child: Column(
              children: <Widget>[
                _buildOverviewBar(ref, markers),
                const SizedBox(height: BsSpacing.sm),
                EditorPlaybackSpeedControl(),
              ],
            ),
          ),
          const Spacer(),
          EditorContextRow(playback: playback),
        ],
      ),
    );
  }

  /// 전체 위치 바: 타구 눈금 탭 = 그 시각으로 이동 + 그 타구 선택, 후보 눈금 탭 = 그 장면으로 이동 + 후보 선택
  Widget _buildOverviewBar(WidgetRef ref, EditorTimelineMarkers markers) {
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    return ValueListenableBuilder<Duration>(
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
    );
  }
}
