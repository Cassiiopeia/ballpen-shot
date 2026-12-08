import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 필름에 표시할 시각 모음: 타구 요점, 타구 구간, 임팩트 후보
/// 타구 요점: 타구마다 임팩트·정점·착지 시각 (필름 점, 누르면 그 시각으로 이동), 타구 구간: 임팩트 ~ 착지 (필름 띠)
class EditorTimelineMarkers {
  const EditorTimelineMarkers({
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
    final List<(int, Duration)> flightKeyMoments = <(int, Duration)>[
      for (final int flightIndex in flightIndices)
        for (final Duration time in _toKeyTimes(flights[flightIndex]))
          (flightIndex, time),
    ];
    return EditorTimelineMarkers(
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
}
