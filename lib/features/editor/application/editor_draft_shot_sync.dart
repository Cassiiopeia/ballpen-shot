import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/editor/application/auto_flight_baseline.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_undo_history.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 분석 중 초안 타구와 편집 상태 맞춤 (#314): 초안 추가 > 최종 결과로 교체 / 버림 / 일반 타구로 남김
/// 초안은 편집이 아니라서 되돌리기 기록·저장 안 한 변경에 넣지 않음
/// 초안 식별 = 임팩트 시각, 손대지 않은 초안 = 자동 결과 기준(AutoFlightBaseline)과 같은 타구
class EditorDraftShotSync {
  EditorDraftShotSync({
    required AutoFlightBaseline autoBaseline,
    required EditorUndoHistory<EditorEditSnapshot> undoHistory,
  }) : _autoBaseline = autoBaseline,
       _undoHistory = undoHistory;

  final AutoFlightBaseline _autoBaseline;
  final EditorUndoHistory<EditorEditSnapshot> _undoHistory;
  // 이번 분석에서 올린 초안의 임팩트 시각 (사용자가 지운 초안도 남아 다시 올리지 않음)
  final Set<Duration> _draftImpactTimes = <Duration>{};

  bool get hasDrafts => _draftImpactTimes.isNotEmpty;

  void clear() => _draftImpactTimes.clear();

  /// 새 초안 추가 (초안이 아닌 타구에 점이 있으면 올리지 않음), 올릴 것이 없으면 state 그대로
  EditorState addDrafts(EditorState state, List<BallFlight> drafts) {
    final bool hasOwnPoints = state.flights.any(
      (BallFlight flight) => flight.points.isNotEmpty && !_isDraft(flight),
    );
    if (hasOwnPoints) return state;
    final List<BallFlight> added = <BallFlight>[
      for (final BallFlight draft in drafts)
        if (draft.impactTime != null && !_isDraft(draft)) draft,
    ];
    if (added.isEmpty) return state;
    _draftImpactTimes.addAll(<Duration>[
      for (final BallFlight draft in added) draft.impactTime!,
    ]);
    _autoBaseline.remember(added);
    return _changeOutsideHistory(
      state,
      (List<BallFlight> flights) =>
          sortByMarkerTime(<BallFlight>[...flights, ...added]),
    );
  }

  /// 최종 결과 직전: 손대지 않은 초안을 걷어 냄 > 걷어 낸 상태와 추가할 타구
  /// 사용자가 고치거나 지운 초안과 같은 순간의 최종 타구는 추가하지 않음
  ({EditorState state, List<BallFlight> flightsToAdd}) takeReplaceableDrafts(
    EditorState state,
    List<BallFlight> finalFlights,
  ) {
    final Set<Duration> untouchedTimes = _findUntouchedTimes(state);
    final List<Duration> userDecidedTimes = <Duration>[
      ..._draftImpactTimes.difference(untouchedTimes),
    ];
    final EditorState cleared = _removeTimes(state, untouchedTimes);
    clear();
    return (
      state: cleared,
      flightsToAdd: <BallFlight>[
        for (final BallFlight flight in finalFlights)
          if (!userDecidedTimes.any(
            (Duration time) => isSameMoment(time, flight.impactTime),
          ))
            flight,
      ],
    );
  }

  /// 최종 결과에 확인된 타구가 없음: 손대지 않은 초안 제거 (고친 초안은 남음)
  EditorState discardDrafts(EditorState state) {
    final EditorState discarded = _removeTimes(
      state,
      _findUntouchedTimes(state),
    );
    clear();
    return discarded;
  }

  /// 최종 결과 없이 끝남(취소·실패): 초안은 저장 안 한 일반 타구로 남김
  EditorState releaseDrafts(EditorState state) {
    if (!hasDrafts) return state;
    final EditorState released = state.copyWith(
      savedContent: state.savedContent.copyWith(
        flights: _withoutTimes(state.savedContent.flights, _draftImpactTimes),
      ),
    );
    clear();
    return released;
  }

  /// 저장할 내용에서 손대지 않은 초안 제외 (화면 밖 분석이 이어지면 최종 결과가 대신함)
  ShotContent toContentWithoutUntouchedDrafts(EditorState state) =>
      state.currentContent.copyWith(
        flights: _withoutTimes(
          state.currentContent.flights,
          _findUntouchedTimes(state),
        ),
      );

  static bool isSameMoment(Duration first, Duration? second) =>
      second != null &&
      (first - second).abs().inMicroseconds <=
          ImpactConfidenceScorer.sameMomentSeconds *
              Duration.microsecondsPerSecond;

  /// 임팩트 시각순 (점이 없는 빈 타구는 맨 뒤)
  static List<BallFlight> sortByMarkerTime(List<BallFlight> flights) {
    const Duration emptyFlightTime = Duration(days: 1);
    return flights..sort(
      (BallFlight first, BallFlight second) =>
          (first.markerTime ?? emptyFlightTime).compareTo(
            second.markerTime ?? emptyFlightTime,
          ),
    );
  }

  bool _isDraft(BallFlight flight) =>
      _draftImpactTimes.contains(flight.impactTime);

  Set<Duration> _findUntouchedTimes(EditorState state) => <Duration>{
    for (final BallFlight flight in state.flights)
      if (_isDraft(flight) && _autoBaseline.of(flight) == flight)
        flight.impactTime!,
  };

  EditorState _removeTimes(EditorState state, Set<Duration> impactTimes) =>
      impactTimes.isEmpty
      ? state
      : _changeOutsideHistory(
          state,
          (List<BallFlight> flights) => _withoutTimes(flights, impactTimes),
        );

  static List<BallFlight> _withoutTimes(
    List<BallFlight> flights,
    Set<Duration> impactTimes,
  ) => <BallFlight>[
    for (final BallFlight flight in flights)
      if (!impactTimes.contains(flight.impactTime)) flight,
  ];

  /// 타구 목록 변화를 지금 상태·저장 기준·되돌리기 기록에 똑같이 적용 (선택한 타구는 따라감)
  EditorState _changeOutsideHistory(
    EditorState state,
    List<BallFlight> Function(List<BallFlight> flights) change,
  ) {
    _undoHistory.rewrite((EditorEditSnapshot snapshot) {
      final List<BallFlight> flights = change(<BallFlight>[
        ...snapshot.flights,
      ]);
      return (
        flights: flights,
        selectedFlightIndex: _followSelection(
          snapshot.flights,
          snapshot.selectedFlightIndex,
          flights,
        ),
        style: snapshot.style,
        selectedPresetId: snapshot.selectedPresetId,
        overlay: snapshot.overlay,
        trim: snapshot.trim,
        isTrimAuto: snapshot.isTrimAuto,
        clipEdit: snapshot.clipEdit,
      );
    });
    final List<BallFlight> flights = change(<BallFlight>[...state.flights]);
    final int? selectedFlightIndex = _followSelection(
      state.flights,
      state.selectedFlightIndex,
      flights,
    );
    return state.copyWith(
      flights: flights,
      savedContent: state.savedContent.copyWith(
        flights: change(<BallFlight>[...state.savedContent.flights]),
      ),
      selectedFlightIndex: () => selectedFlightIndex,
      selectedPointIndex: () =>
          selectedFlightIndex == null ? null : state.selectedPointIndex,
    );
  }

  static int? _followSelection(
    List<BallFlight> before,
    int? selectedIndex,
    List<BallFlight> after,
  ) {
    if (selectedIndex == null || selectedIndex >= before.length) return null;
    final int followed = after.indexWhere(
      (BallFlight flight) => identical(flight, before[selectedIndex]),
    );
    return followed < 0 ? null : followed;
  }
}
