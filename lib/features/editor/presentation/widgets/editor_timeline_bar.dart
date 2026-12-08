import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/application/film_thumbnails.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_film_strip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 아래 판 타임라인 (모든 탭·타격 순간 고르기 공통): 타구 줄(상황별) > 필름(판 전체 폭) > 재생 줄
/// 필름 (#313): 썸네일, 가운데 고정선 + 시각, 타구 구간 띠·요점 점·후보 고리
/// 타격 순간 고르기를 시작하면 재생 멈춤
class EditorTimelineBar extends ConsumerWidget {
  const EditorTimelineBar({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<bool>(
      impactPickProvider.select((ImpactPickState state) => state.isPicking),
      (_, bool isPicking) {
        if (isPicking && playback.isPlaying.value) playback.togglePlayback();
      },
    );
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
          EditorContextRow(playback: playback),
          SizedBox(
            height: BsSizes.scrubStripHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
              child: _buildFilmStrip(ref, markers),
            ),
          ),
          EditorPlaybackRow(playback: playback),
        ],
      ),
    );
  }

  /// 필름: 타구 요점 점 누르면 그 타구 선택 + 그 시각, 후보 고리 누르면 그 장면 + 옵션 시트 닫기(타구 줄의 궤적 만들기)
  Widget _buildFilmStrip(WidgetRef ref, EditorTimelineMarkers markers) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    final Duration videoDuration = playback.videoDuration;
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
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsFilmStrip(
          progress: playback.toProgress(position),
          cellCount: FilmStripPlan.cellCountFor(videoDuration),
          thumbnails: thumbnails,
          timeLabel: PlaybackTimeFormatter.format(position),
          bands: <(double, double)>[
            for (final (Duration start, Duration end) in markers.flightSpans)
              (playback.toProgress(start), playback.toProgress(end)),
          ],
          markers: <double>[
            for (final Duration time in markers.flightKeyTimes)
              playback.toProgress(time),
          ],
          onMarkerPressed: (int markerIndex) {
            editorNotifier.selectFlight(
              markers.flightKeyFlightIndices[markerIndex],
            );
            autoTrackNotifier.selectPossible(null);
          },
          hintMarkers: <double>[
            for (final Duration time in markers.possibleTimes)
              playback.toProgress(time),
          ],
          selectedHintIndex: markers.selectedPossibleIndex,
          onHintMarkerPressed: (int possibleIndex) {
            autoTrackNotifier.selectPossible(possibleIndex);
            editorNotifier.closeOptionSheet();
          },
          onChanged: playback.seekToProgress,
        );
      },
    );
  }
}
