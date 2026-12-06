import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auto_track/application/auto_track_notifier.dart';
import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/trajectory_extrapolated_tail.dart';
import '../../trajectory/domain/trajectory_landing_bend.dart';
import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'auto_flight_baseline.dart';
import 'editor_session.dart';
import 'editor_state.dart';
import 'editor_undo_history.dart';
import 'trajectory_point_editing.dart';

final editorProvider =
    NotifierProvider.autoDispose<EditorNotifier, EditorState>(
      EditorNotifier.new,
    );

/// 편집 상태 변경: 타구 추가·선택·삭제, 선택한 타구의 점 추가·이동·삭제, 스타일, 탭 선택, 되돌리기
class EditorNotifier extends Notifier<EditorState> {
  // 되돌리기 최대 단계
  static const int maximumUndoDepth = 50;

  static const List<double> playbackSpeeds = [0.25, 0.5, 1.0];

  final EditorUndoHistory<EditorEditSnapshot> _undoHistory =
      EditorUndoHistory<EditorEditSnapshot>(maximumDepth: maximumUndoDepth);

  /// 자동 감지 타구의 원래 모습 ("자동 결과로 복원" 기준)
  final AutoFlightBaseline autoBaseline = AutoFlightBaseline();

  @override
  EditorState build() {
    _undoHistory.clear();
    return _createInitialState(ref.watch(editorSessionProvider));
  }

  /// 세션의 편집 내용으로 시작 (그 내용이 변경 여부 비교 기준, 타구는 아무것도 선택하지 않음)
  EditorState _createInitialState(EditorSession session) {
    autoBaseline
      ..clear()
      ..remember(session.content.flights);
    final bool shouldOpenAnalysisTab =
        session.hasNoAnalysisResult && ref.read(isAutoTrackSupportedProvider);
    return EditorState(
      flights: session.content.flights,
      style: session.content.style,
      selectedPresetId: session.content.selectedPresetId,
      isMirrored: session.content.isMirrored,
      savedContent: session.content,
      // 기본은 재생 탭(시트 닫힘), 분석 결과 없거나 실패한 대상은 분석 탭 시트를 열어 둠 (분석 못 하는 웹 제외)
      selectedTab: shouldOpenAnalysisTab
          ? EditorTab.analysis
          : EditorTab.playback,
      isOptionSheetOpen: shouldOpenAnalysisTab,
    );
  }

  /// 현재 시각 화면 좌표에 점 추가(저장 좌표로 변환), 같은 시각 점이 있으면 위치 교체 (타구가 없으면 새 타구)
  void addOrReplacePoint(Duration time, Offset framePosition) {
    _recordUndoSnapshot();
    final newPoint = TrajectoryPoint(
      time: time,
      position: state.toStoredPosition(framePosition, time),
    );
    final nextPoints = TrajectoryPointEditing.withPointAtTime(
      state.points,
      newPoint,
    );
    _replaceSelectedFlightPoints(
      nextPoints,
      selectedPointIndex: nextPoints.indexOf(newPoint),
    );
  }

  /// 선택한 타구의 점 목록 전체 교체: 되돌리기 기록 1회, 시간순 정렬, 화면 안으로 제한
  void replacePoints(List<TrajectoryPoint> points) {
    _recordUndoSnapshot();
    _replaceSelectedFlightPoints([
      for (final point in points)
        TrajectoryPoint(
          time: point.time,
          position: TrajectoryPointEditing.clampToFrame(point.position),
        ),
    ], selectedPointIndex: null);
  }

  /// 타구 여러 개를 한 번에 추가 (자동 감지 결과 적용): 되돌리기 기록 1회
  /// 점이 없는 기존 타구는 버리고, 전체를 임팩트 시각순으로 정렬 (shouldSelectAdded면 추가한 첫 타구를 선택)
  void addFlights(
    List<BallFlight> addedFlights, {
    bool shouldSelectAdded = true,
  }) {
    if (addedFlights.isEmpty) return;
    _recordUndoSnapshot();
    autoBaseline.remember(addedFlights);
    final nextFlights =
        [
          for (final flight in state.flights)
            if (flight.points.isNotEmpty) flight,
          ...addedFlights,
        ]..sort(
          (first, second) => (first.markerTime ?? Duration.zero).compareTo(
            second.markerTime ?? Duration.zero,
          ),
        );
    state = state.copyWith(
      flights: nextFlights,
      selectedFlightIndex: () =>
          shouldSelectAdded ? nextFlights.indexOf(addedFlights.first) : null,
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 빈 타구를 추가하고 선택 (이후 찍는 점이 새 타구에 들어감). 이미 빈 타구가 선택돼 있으면 그대로
  void addEmptyFlight() {
    if (state.selectedFlight?.points.isEmpty ?? false) return;
    _recordUndoSnapshot();
    final nextFlights = [...state.flights, BallFlight()];
    state = state.copyWith(
      flights: nextFlights,
      selectedFlightIndex: () => nextFlights.length - 1,
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 타구 선택 (null이면 선택 해제)
  void selectFlight(int? flightIndex) {
    if (flightIndex != null &&
        (flightIndex < 0 || flightIndex >= state.flights.length)) {
      return;
    }
    if (flightIndex == state.selectedFlightIndex) return;
    state = state.copyWith(
      selectedFlightIndex: () => flightIndex,
      selectedPointIndex: () => null,
    );
  }

  /// 선택한 타구 삭제 > 선택 없음
  void removeSelectedFlight() {
    final int? flightIndex = state.selectedFlightIndex;
    if (flightIndex == null || flightIndex >= state.flights.length) return;
    _recordUndoSnapshot();
    final nextFlights = List.of(state.flights)..removeAt(flightIndex);
    state = state.copyWith(
      flights: nextFlights,
      selectedFlightIndex: () => null,
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 선택한 타구의 점을 자동 감지 때 모습으로 되돌림 (바뀐 곳이 없으면 그대로)
  void restoreSelectedFlightToAuto() {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) return;
    final BallFlight? original = autoBaseline.originalIfEdited(selectedFlight);
    if (original == null) return;
    _recordUndoSnapshot();
    _replaceSelectedFlightPoints(
      original.points,
      selectedPointIndex: null,
      replacedTail: original.extrapolatedTail,
    );
  }

  /// 드래그 시작: 되돌리기 기록 1회 + 선택
  void beginPointDrag(int index) {
    if (!_isValidPointIndex(index)) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      selectedPointIndex: () => index,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 드래그 중 위치 갱신: displayTime(없으면 점 시각) 화면 좌표 > 저장 좌표 (되돌리기 기록 없음)
  /// 외삽 착지 점이면 그 점만이 아니라 꼬리 전체를 휘어 이음 (#249)
  void movePoint(int index, Offset framePosition, {Duration? displayTime}) {
    if (!_isValidPointIndex(index)) return;
    final nextPoints = List.of(state.points);
    final Duration pointTime = nextPoints[index].time;
    final Offset storedPosition = state.toStoredPosition(
      framePosition,
      displayTime ?? pointTime,
    );
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight != null &&
        index == selectedFlight.extrapolatedLandingIndex) {
      state = state.copyWith(
        flights: _flightsWithSelected(
          TrajectoryLandingBend.moveLanding(selectedFlight, storedPosition),
        ),
      );
      return;
    }
    nextPoints[index] = TrajectoryPoint(
      time: pointTime,
      position: storedPosition,
    );
    state = state.copyWith(flights: _flightsWithSelectedPoints(nextPoints));
  }

  void removePoint(int index) {
    if (!_isValidPointIndex(index)) return;
    _recordUndoSnapshot();
    _replaceSelectedFlightPoints(
      List.of(state.points)..removeAt(index),
      selectedPointIndex: null,
    );
  }

  void selectPoint(int? index) {
    if (index != null && !_isValidPointIndex(index)) return;
    state = state.copyWith(selectedPointIndex: () => index);
  }

  void applyPreset(TrajectoryPreset preset) {
    if (state.selectedPresetId == preset.id) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      style: preset.style,
      selectedPresetId: () => preset.id,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 스타일 일부 변경 > 프리셋 선택 해제
  void updateStyle(TrajectoryStyle Function(TrajectoryStyle current) change) {
    final nextStyle = change(state.style);
    if (nextStyle == state.style) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      style: nextStyle,
      selectedPresetId: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 탭 고르기 > 그 탭의 옵션 시트 열기
  void selectTab(EditorTab tab) =>
      state = state.copyWith(selectedTab: tab, isOptionSheetOpen: true);

  /// 탭 누르기: 열린 같은 탭이면 시트 닫기, 아니면 그 탭으로 열기
  void toggleOptionSheet(EditorTab tab) {
    if (state.isOptionSheetOpen && state.selectedTab == tab) {
      closeOptionSheet();
      return;
    }
    selectTab(tab);
  }

  void closeOptionSheet() => state = state.copyWith(isOptionSheetOpen: false);

  void toggleMirror() => state = state.copyWith(isMirrored: !state.isMirrored);

  void toggleTrajectoryVisibility() =>
      state = state.copyWith(isTrajectoryVisible: !state.isTrajectoryVisible);

  void toggleFullPath() =>
      state = state.copyWith(isFullPathVisible: !state.isFullPathVisible);

  void setPlaybackSpeed(double speed) {
    if (!playbackSpeeds.contains(speed)) return;
    state = state.copyWith(playbackSpeed: speed);
  }

  void undo() {
    final EditorEditSnapshot? snapshot = _undoHistory.takeUndo(_takeSnapshot());
    if (snapshot != null) _restoreSnapshot(snapshot);
  }

  void redo() {
    final EditorEditSnapshot? snapshot = _undoHistory.takeRedo(_takeSnapshot());
    if (snapshot != null) _restoreSnapshot(snapshot);
  }

  void reset() {
    _undoHistory.clear();
    state = _createInitialState(ref.read(editorSessionProvider));
  }

  /// 선택한 타구의 점만 바꾼 타구 목록 (선택한 타구가 없으면 새 타구를 맨 뒤에 추가)
  List<BallFlight> _flightsWithSelectedPoints(
    List<TrajectoryPoint> points, {
    TrajectoryExtrapolatedTail? replacedTail,
  }) {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) {
      return [...state.flights, BallFlight(points: points)];
    }
    return _flightsWithSelected(
      selectedFlight.withPoints(points, replacedTail: replacedTail),
    );
  }

  /// 선택한 타구를 replacedFlight로 바꾼 타구 목록
  List<BallFlight> _flightsWithSelected(BallFlight replacedFlight) {
    final BallFlight? selectedFlight = state.selectedFlight;
    return [
      for (final flight in state.flights)
        identical(flight, selectedFlight) ? replacedFlight : flight,
    ];
  }

  void _replaceSelectedFlightPoints(
    List<TrajectoryPoint> points, {
    required int? selectedPointIndex,
    TrajectoryExtrapolatedTail? replacedTail,
  }) {
    state = state.copyWith(
      flights: _flightsWithSelectedPoints(points, replacedTail: replacedTail),
      selectedFlightIndex: () =>
          state.selectedFlightIndex ?? state.flights.length,
      selectedPointIndex: () => selectedPointIndex,
      canUndo: true,
      canRedo: false,
    );
  }

  EditorEditSnapshot _takeSnapshot() => (
    flights: state.flights,
    selectedFlightIndex: state.selectedFlightIndex,
    style: state.style,
    selectedPresetId: state.selectedPresetId,
  );

  void _recordUndoSnapshot() => _undoHistory.record(_takeSnapshot());

  void _restoreSnapshot(EditorEditSnapshot snapshot) {
    state = state.copyWith(
      flights: snapshot.flights,
      selectedFlightIndex: () => snapshot.selectedFlightIndex,
      style: snapshot.style,
      selectedPresetId: () => snapshot.selectedPresetId,
      selectedPointIndex: () => null,
      canUndo: _undoHistory.canUndo,
      canRedo: _undoHistory.canRedo,
    );
  }

  bool _isValidPointIndex(int index) =>
      index >= 0 && index < state.points.length;
}
