import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 눈금자·스크러버에 표시할 시각 모음: 선택한 타구의 점(•), 타구별 임팩트(◆), 임팩트 후보(○)
/// 눈금 순서는 표시 시각이 있는 타구만 (flightIndices[눈금 번호] = 타구 번호)
/// 타구 요점: 타구마다 임팩트·정점·착지 시각 (스크럽 줄 점, 누르면 그 시각으로 이동), 타구 구간: 임팩트 ~ 착지 (필름 띠)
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
    this.flightKeyTimes = const <Duration>[],
    this.flightKeyFlightIndices = const <int>[],
    this.flightSpans = const <(Duration, Duration)>[],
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
    final List<(int, Duration)> flightKeyMoments = <(int, Duration)>[
      for (final int flightIndex in flightIndices)
        for (final Duration time in _toKeyTimes(flights[flightIndex]))
          (flightIndex, time),
    ];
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
      flightKeyTimes: <Duration>[
        for (final (_, Duration time) in flightKeyMoments) time,
      ],
      flightKeyFlightIndices: <int>[
        for (final (int flightIndex, _) in flightKeyMoments) flightIndex,
      ],
      flightSpans: <(Duration, Duration)>[
        for (final int flightIndex in flightIndices)
          if (_toKeyTimes(flights[flightIndex]) case final List<Duration> keys
              when keys.length > 1)
            (keys.first, keys.last),
      ],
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
  // 타구 요점 시각과 그 점이 속한 타구 번호 (같은 순서)
  final List<Duration> flightKeyTimes;
  final List<int> flightKeyFlightIndices;
  // 타구마다 임팩트 ~ 착지 (요점이 2개 이상인 타구만)
  final List<(Duration, Duration)> flightSpans;

  /// 타구 1개 > 요점 시각 (임팩트, 정점: 화면에서 가장 높은 점, 착지: 마지막 점), 같은 시각은 하나로
  static List<Duration> _toKeyTimes(BallFlight flight) {
    final Duration? impactTime = flight.markerTime;
    final List<TrajectoryPoint> points = flight.points;
    if (impactTime == null) return const <Duration>[];
    if (points.isEmpty) return <Duration>[impactTime];
    final TrajectoryPoint apexPoint = points.reduce(
      (TrajectoryPoint highest, TrajectoryPoint point) =>
          point.position.dy < highest.position.dy ? point : highest,
    );
    return <Duration>{impactTime, apexPoint.time, points.last.time}.toList()
      ..sort();
  }

  /// 타구 번호 > 눈금 번호 (표시 시각이 없는 타구는 null)
  static int? _toMarkerIndex(List<int> flightIndices, int flightIndex) {
    final int markerIndex = flightIndices.indexOf(flightIndex);
    return markerIndex < 0 ? null : markerIndex;
  }
}
