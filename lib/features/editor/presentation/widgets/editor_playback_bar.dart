import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 줄: 재생·정지, 스크러버(선택한 타구의 점, 타구별 임팩트, 임팩트 후보), 이전·다음 프레임
/// 타구 눈금을 누르면 그 타구를 선택, 후보 눈금을 누르면 그 장면으로 이동해 궤적 만들기를 물어봄
class EditorPlaybackBar extends ConsumerWidget {
  const EditorPlaybackBar({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _playLabel = '재생';
  static const String _pauseLabel = '정지';
  static const String _previousFrameLabel = '이전 프레임';
  static const String _nextFrameLabel = '다음 프레임';
  static const int _previousFrameCount = -1;
  static const int _nextFrameCount = 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (List<BallFlight> flights, int? selectedFlightIndex) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.flights, state.selectedFlightIndex),
      ),
    );
    final (
      List<AutoTrackCandidate> possibleShots,
      int? selectedPossibleIndex,
    ) = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) =>
            (state.possibleShots, state.selectedPossibleIndex),
      ),
    );
    final List<int> markedFlightIndices = _listMarkedFlightIndices(flights);
    final _ScrubberMarkers scrubberMarkers = _toScrubberMarkers(
      flights: flights,
      markedFlightIndices: markedFlightIndices,
      selectedFlightIndex: selectedFlightIndex,
      possibleShots: possibleShots,
      selectedPossibleIndex: selectedPossibleIndex,
    );
    void onFlightMarkerPressed(int markerIndex) {
      ref
          .read(editorProvider.notifier)
          .selectFlight(markedFlightIndices[markerIndex]);
      ref.read(autoTrackProvider.notifier).selectPossible(null);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          _buildPlayPauseButton(),
          const SizedBox(width: BsSpacing.md),
          Expanded(
            child: _buildScrubber(
              scrubberMarkers,
              onFlightMarkerPressed,
              ref.read(autoTrackProvider.notifier).selectPossible,
            ),
          ),
          const SizedBox(width: BsSpacing.sm),
          BsIconButton(
            icon: Icons.chevron_left_rounded,
            semanticLabel: _previousFrameLabel,
            hasGlassBackground: false,
            onPressed: () => playback.stepFrames(_previousFrameCount),
          ),
          BsIconButton(
            icon: Icons.chevron_right_rounded,
            semanticLabel: _nextFrameLabel,
            hasGlassBackground: false,
            onPressed: () => playback.stepFrames(_nextFrameCount),
          ),
        ],
      ),
    );
  }

  /// 표시 시각이 있는 타구만 눈금으로 (눈금 순서 > 타구 번호)
  static List<int> _listMarkedFlightIndices(List<BallFlight> flights) => <int>[
    for (final (int flightIndex, BallFlight flight) in flights.indexed)
      if (flight.markerTime != null) flightIndex,
  ];

  /// 편집·분석 상태 > 스크러버 눈금 (선택 타구의 점, 타구 표시, 후보 표시와 각 선택)
  _ScrubberMarkers _toScrubberMarkers({
    required List<BallFlight> flights,
    required List<int> markedFlightIndices,
    required int? selectedFlightIndex,
    required List<AutoTrackCandidate> possibleShots,
    required int? selectedPossibleIndex,
  }) {
    return (
      points: <double>[
        if (selectedFlightIndex != null && selectedFlightIndex < flights.length)
          for (final TrajectoryPoint point
              in flights[selectedFlightIndex].points)
            playback.toProgress(point.time),
      ],
      flights: <double>[
        for (final int flightIndex in markedFlightIndices)
          playback.toProgress(flights[flightIndex].markerTime!),
      ],
      selectedFlight: selectedFlightIndex == null
          ? null
          : markedFlightIndices.indexOf(selectedFlightIndex),
      possibles: <double>[
        for (final AutoTrackCandidate possible in possibleShots)
          playback.toProgress(possible.impactTime),
      ],
      selectedPossible: selectedPossibleIndex,
    );
  }

  Widget _buildPlayPauseButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return BsIconButton(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          semanticLabel: isPlaying ? _pauseLabel : _playLabel,
          onPressed: playback.togglePlayback,
        );
      },
    );
  }

  /// 재생 시각으로 다시 빌드되는 범위는 스크러버 하나
  Widget _buildScrubber(
    _ScrubberMarkers scrubberMarkers,
    ValueChanged<int> onFlightMarkerPressed,
    ValueChanged<int> onPossibleMarkerPressed,
  ) {
    return ValueListenableBuilder<Duration>(
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsScrubber(
          value: playback.toProgress(position),
          markers: scrubberMarkers.points,
          emphasisMarkers: scrubberMarkers.flights,
          selectedEmphasisIndex: scrubberMarkers.selectedFlight,
          onEmphasisMarkerPressed: onFlightMarkerPressed,
          hintMarkers: scrubberMarkers.possibles,
          selectedHintIndex: scrubberMarkers.selectedPossible,
          onHintMarkerPressed: onPossibleMarkerPressed,
          onChanged: playback.seekToProgress,
        );
      },
    );
  }
}

/// 스크러버 눈금 위치(0..1): 선택한 타구의 점, 타구별 임팩트, 임팩트 후보
typedef _ScrubberMarkers = ({
  List<double> points,
  List<double> flights,
  int? selectedFlight,
  List<double> possibles,
  int? selectedPossible,
});
