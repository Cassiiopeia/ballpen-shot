import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/library/domain/output_timeline.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_slow_motion_badge.dart';
import 'package:ballpen_shot/features/editor/application/supported_slow_factor.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_scorecard_editing.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/application/film_thumbnails.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/record_option_group_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/presentation/design/components/bs_film_strip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 아래 판 타임라인 (모든 탭·치는 순간 지정 공통): 폭 전체 필름 한 줄
/// 필름 (#313): 썸네일, 가운데 고정선 + 시각, 타구 구간 띠·요점 점·후보 고리
/// 자른 구간이 있으면 필름 전체를 폭에 맞추고 끌 수 있는 손잡이 표시
/// 기록 탭 스코어 묶음에서는 스코어 표시 보이는 구간 손잡이
/// 치는 순간 지정를 시작하면 재생 멈춤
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
    final (double slowFactor, List<BallFlight> flights) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.clipEdit.supportedSlowFactor, state.flights),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
          child: EditorSlowMotionBadge(videoDuration: playback.videoDuration),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
          child: SizedBox(
            height: BsSizes.scrubStripHeight,
            // 배속을 바꾸면 느린 구간의 칸이 스스로 늘어나고 줄어듦
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: slowFactor),
              duration: BsMotion.resolve(context, BsMotion.slow),
              curve: BsMotion.curve,
              builder: (BuildContext context, double factor, _) =>
                  _buildFilmStrip(
                    ref,
                    markers,
                    OutputTimeline.of(
                      videoDuration: playback.videoDuration,
                      slowFactor: factor,
                      flights: flights,
                    ),
                  ),
            ),
          ),
        ),
      ],
    );
  }

  /// 필름: 타구 요점 점 누르면 그 타구 선택 + 그 시각, 후보 고리 누르면 그 장면 + 옵션 시트 닫기(영상 위 줄의 궤적 만들기)
  /// 필름의 가로 자리는 저장 영상 시각 기준 (timeline)
  Widget _buildFilmStrip(
    WidgetRef ref,
    EditorTimelineMarkers markers,
    OutputTimeline timeline,
  ) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    final Duration videoDuration = playback.videoDuration;
    final int outputMicroseconds = timeline.outputDuration.inMicroseconds;
    double toStrip(Duration time) => outputMicroseconds == 0
        ? 0
        : timeline.toOutput(time).inMicroseconds / outputMicroseconds;
    Duration toTime(double strip) => timeline.toSource(
      Duration(microseconds: (outputMicroseconds * strip).round()),
    );
    final int cellCount = FilmStripPlan.cellCountFor(videoDuration);
    final List<double>? cellEdges = timeline.segments.length == 1
        ? null
        : <double>[
            for (int edge = 0; edge <= cellCount; edge++)
              toStrip(videoDuration * (edge / cellCount)),
          ];
    final List<Uint8List> thumbnails = _watchThumbnails(ref);
    // 스코어 표시 보이는 구간 손잡이 (기록 탭 스코어 묶음에서만)
    final RecordOptionGroup recordGroup = ref.watch(recordOptionGroupProvider);
    final ShotScorecard? rangeScorecard = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            EditorScorecardEditing.isRangeEditable(state, recordGroup)
            ? state.overlay.scorecard
            : null,
      ),
    );
    // 자른 구간: 밖은 어둡게, 안은 노란 선, 끌 수 있는 손잡이 (스코어 구간 손잡이가 없을 때)
    final (ShotTrimRange? trim, bool isTrimAuto) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.trim, state.isTrimAuto),
      ),
    );
    // 자동으로 켜고 끌 때만 손잡이가 미끄러짐 (끄는 손가락은 바로 따라감)
    final bool isSliding =
        (isTrimAuto || trim == null) && !BsMotion.isReduced(ref.context);
    final Offset keptTarget = trim == null
        ? const Offset(0, 1)
        : Offset(toStrip(trim.start), toStrip(trim.end));
    return TweenAnimationBuilder<Offset>(
      tween: Tween<Offset>(end: keptTarget),
      duration: isSliding ? BsMotion.slow : Duration.zero,
      curve: BsMotion.spring,
      builder: (BuildContext context, Offset kept, _) =>
          ValueListenableBuilder<Duration>(
            valueListenable: playback.position,
            builder: (BuildContext context, Duration position, _) {
              // 전체로 돌아가는 동안에도 손잡이를 끝까지 보냄
              final bool isKeptShown =
                  trim != null || kept != const Offset(0, 1);
              final (double, double)? keptRange = isKeptShown
                  ? (kept.dx, kept.dy)
                  : null;
              return BsFilmStrip(
                progress: toStrip(position),
                cellCount: cellCount,
                cellEdges: cellEdges,
                thumbnails: thumbnails,
                timeLabel: PlaybackTimeFormatter.format(position),
                bands: <(double, double)>[
                  for (final (Duration start, Duration end)
                      in markers.flightSpans)
                    (toStrip(start), toStrip(end)),
                ],
                markers: <double>[
                  for (final Duration time in markers.flightKeyTimes)
                    toStrip(time),
                ],
                onMarkerPressed: (int markerIndex) {
                  editorNotifier.selectFlight(
                    markers.flightKeyFlightIndices[markerIndex],
                  );
                  autoTrackNotifier.selectPossible(null);
                },
                hintMarkers: <double>[
                  for (final Duration time in markers.possibleTimes)
                    toStrip(time),
                ],
                selectedHintIndex: markers.selectedPossibleIndex,
                onHintMarkerPressed: (int possibleIndex) {
                  autoTrackNotifier.selectPossible(possibleIndex);
                  editorNotifier.closeOptionSheet();
                },
                onChanged: (double strip) =>
                    playback.seekToProgress(playback.toProgress(toTime(strip))),
                keptRange: keptRange,
                isFittedToWidth: trim != null && rangeScorecard == null,
                range: rangeScorecard == null
                    ? keptRange
                    : (
                        toStrip(rangeScorecard.visibleFrom ?? Duration.zero),
                        toStrip(rangeScorecard.visibleUntil ?? videoDuration),
                      ),
                onRangeDragStart: editorNotifier.recordUndoPoint,
                onRangeDragged: (bool isStart, double progress) =>
                    rangeScorecard == null
                    ? _dragTrim(ref, isStart, toTime(progress))
                    : _dragScorecardRange(ref, isStart, toTime(progress)),
                onRangeDragEnd: (bool isStart) => rangeScorecard == null
                    ? EditorTrimEditing.warnIfFlightsCut(ref)
                    : _revealRangeEdge(ref, isStart),
              );
            },
          ),
    );
  }

  /// 손잡이 끌기 > 직접 고른 자르기 구간 > 옮기는 끝의 장면
  void _dragTrim(WidgetRef ref, bool isStart, Duration time) {
    EditorTrimEditing.dragEdge(
      ref,
      isStart: isStart,
      time: time,
      videoDuration: playback.videoDuration,
    );
    playback.seekTo(time);
  }

  /// 필름 썸네일 (분석 영상이 없거나 읽기 전이면 빈 목록)
  List<Uint8List> _watchThumbnails(WidgetRef ref) {
    final String? videoPath = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisVideoPath,
      ),
    );
    if (videoPath == null) return const <Uint8List>[];
    return ref
            .watch(
              filmThumbnailsProvider((
                videoPath: videoPath,
                videoDuration: playback.videoDuration,
              )),
            )
            .value ??
        const <Uint8List>[];
  }

  /// 손잡이 끌기 > 스코어 표시 보이는 구간 > 옮기는 끝의 장면
  void _dragScorecardRange(WidgetRef ref, bool isStart, Duration time) {
    final ShotScorecard scorecard = ref.read(editorProvider).overlay.scorecard;
    EditorScorecardEditing.apply(
      ref.read(editorProvider.notifier),
      EditorScorecardEditing.withDraggedRange(
        scorecard,
        from: isStart ? time : scorecard.visibleFrom ?? Duration.zero,
        until: isStart
            ? scorecard.visibleUntil ?? playback.videoDuration
            : time,
        videoDuration: playback.videoDuration,
        isStartDragged: isStart,
      ),
    );
    _revealRangeEdge(ref, isStart);
  }

  /// 옮기는 끝의 영상 장면으로 (표시가 다 나타난 시각)
  void _revealRangeEdge(WidgetRef ref, bool isStart) {
    final ShotScorecard scorecard = ref.read(editorProvider).overlay.scorecard;
    playback.seekTo(
      isStart
          ? (scorecard.visibleFrom ?? Duration.zero) +
                OverlayFadeWindow.fadeDuration
          : (scorecard.visibleUntil ?? playback.videoDuration) -
                OverlayFadeWindow.fadeDuration,
    );
  }
}
