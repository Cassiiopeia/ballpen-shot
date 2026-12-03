import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 눈금자·스크러버에 표시할 시각 모음: 선택한 타구의 점(•), 타구별 임팩트(◆), 임팩트 후보(○)
/// 눈금 순서는 표시 시각이 있는 타구만 (flightIndices[눈금 번호] = 타구 번호)
class EditorTimelineMarkers {
  const EditorTimelineMarkers({
    required this.pointTimes,
    required this.selectedPointIndex,
    required this.flightTimes,
    required this.flightIndices,
    required this.flightNumberLabels,
    required this.selectedFlightMarkerIndex,
    required this.possibleTimes,
    required this.selectedPossibleIndex,
  });

  /// 편집·분석 상태 > 표시 시각
  factory EditorTimelineMarkers.from({
    required EditorState editorState,
    required AutoTrackState autoTrackState,
  }) {
    final List<BallFlight> flights = editorState.flights;
    final List<int> flightIndices = <int>[
      for (final (int flightIndex, BallFlight flight) in flights.indexed)
        if (flight.markerTime != null) flightIndex,
    ];
    final int? selectedFlightIndex = editorState.selectedFlightIndex;
    return EditorTimelineMarkers(
      pointTimes: <Duration>[
        for (final TrajectoryPoint point in editorState.points) point.time,
      ],
      selectedPointIndex: editorState.selectedPointIndex,
      flightTimes: <Duration>[
        for (final int flightIndex in flightIndices)
          flights[flightIndex].markerTime!,
      ],
      flightIndices: flightIndices,
      flightNumberLabels: <String>[
        for (final (int markerIndex, _) in flightIndices.indexed)
          '${markerIndex + 1}',
      ],
      selectedFlightMarkerIndex: selectedFlightIndex == null
          ? null
          : _toMarkerIndex(flightIndices, selectedFlightIndex),
      possibleTimes: <Duration>[
        for (final AutoTrackCandidate possible in autoTrackState.possibleShots)
          possible.impactTime,
      ],
      selectedPossibleIndex: autoTrackState.selectedPossibleIndex,
    );
  }

  final List<Duration> pointTimes;
  final int? selectedPointIndex;
  final List<Duration> flightTimes;
  final List<int> flightIndices;
  // 눈금에 붙일 타구 번호 ("1", "2", ...): FlightNumbering과 같은 번호
  final List<String> flightNumberLabels;
  final int? selectedFlightMarkerIndex;
  final List<Duration> possibleTimes;
  final int? selectedPossibleIndex;

  /// 타구 번호 > 눈금 번호 (표시 시각이 없는 타구는 null)
  static int? _toMarkerIndex(List<int> flightIndices, int flightIndex) {
    final int markerIndex = flightIndices.indexOf(flightIndex);
    return markerIndex < 0 ? null : markerIndex;
  }
}
