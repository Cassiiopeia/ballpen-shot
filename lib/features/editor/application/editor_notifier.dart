import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'editor_session.dart';
import 'editor_state.dart';

final editorProvider =
    NotifierProvider.autoDispose<EditorNotifier, EditorState>(
      EditorNotifier.new,
    );

/// 되돌리기 한 단계: 타구 목록, 선택한 타구, 스타일, 프리셋 선택
typedef _EditSnapshot = ({
  List<BallFlight> flights,
  int? selectedFlightIndex,
  TrajectoryStyle style,
  String? selectedPresetId,
});

/// 편집 상태 변경: 타구 추가·선택·삭제, 선택한 타구의 점 추가·이동·삭제, 스타일, 도구 선택, 되돌리기
class EditorNotifier extends Notifier<EditorState> {
  // 되돌리기 최대 단계
  static const int maximumUndoDepth = 50;
  // 같은 시각으로 보는 허용 오차 (ms)
  static const int sameTimeToleranceMilliseconds = 8;

  static const List<double> playbackSpeeds = [0.25, 0.5, 1.0];

  final List<_EditSnapshot> _undoStack = [];
  final List<_EditSnapshot> _redoStack = [];

  @override
  EditorState build() {
    _undoStack.clear();
    _redoStack.clear();
    return _createInitialState(ref.watch(editorSessionProvider));
  }

  /// 세션의 편집 내용으로 시작 (그 내용이 변경 여부 비교 기준)
  EditorState _createInitialState(EditorSession session) {
    return EditorState(
      flights: session.content.flights,
      selectedFlightIndex: session.content.flights.isEmpty ? null : 0,
      style: session.content.style,
      selectedPresetId: session.content.selectedPresetId,
      isMirrored: session.content.isMirrored,
      savedContent: session.content,
    );
  }

  /// 현재 시각에 점 추가, 같은 시각 점이 있으면 위치 교체 (타구가 없으면 새 타구를 만들어 넣음)
  void addOrReplacePoint(Duration time, Offset normalizedPosition) {
    _recordUndoSnapshot();
    final newPoint = TrajectoryPoint(
      time: time,
      position: _clampToFrame(normalizedPosition),
    );
    final nextPoints = [
      for (final point in state.points)
        if (!_isSameTime(point.time, time)) point,
      newPoint,
    ]..sort((first, second) => first.time.compareTo(second.time));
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
          position: _clampToFrame(point.position),
        ),
    ], selectedPointIndex: null);
  }

  /// 타구 여러 개를 한 번에 추가 (자동 감지 결과 적용): 되돌리기 기록 1회
  /// 점이 없는 기존 타구는 버리고, 전체를 임팩트 시각순으로 정렬한 뒤 추가한 첫 타구를 선택
  void addFlights(List<BallFlight> addedFlights) {
    if (addedFlights.isEmpty) return;
    _recordUndoSnapshot();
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
      selectedFlightIndex: () => nextFlights.indexOf(addedFlights.first),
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

  void selectFlight(int flightIndex) {
    if (flightIndex < 0 || flightIndex >= state.flights.length) return;
    if (flightIndex == state.selectedFlightIndex) return;
    state = state.copyWith(
      selectedFlightIndex: () => flightIndex,
      selectedPointIndex: () => null,
    );
  }

  /// 선택한 타구 삭제 > 앞 타구 선택 (남은 타구가 없으면 선택 없음)
  void removeSelectedFlight() {
    final int? flightIndex = state.selectedFlightIndex;
    if (flightIndex == null || flightIndex >= state.flights.length) return;
    _recordUndoSnapshot();
    final nextFlights = List.of(state.flights)..removeAt(flightIndex);
    state = state.copyWith(
      flights: nextFlights,
      selectedFlightIndex: () =>
          nextFlights.isEmpty ? null : (flightIndex > 0 ? flightIndex - 1 : 0),
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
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

  /// 드래그 중 위치 갱신 (되돌리기 기록 없음)
  void movePoint(int index, Offset normalizedPosition) {
    if (!_isValidPointIndex(index)) return;
    final nextPoints = List.of(state.points);
    nextPoints[index] = TrajectoryPoint(
      time: nextPoints[index].time,
      position: _clampToFrame(normalizedPosition),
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

  /// 같은 도구를 다시 누르면 옵션 띠 닫힘
  void selectTool(EditorTool tool) => state = state.copyWith(
    selectedTool: () => state.selectedTool == tool ? null : tool,
  );

  void toggleMirror() => state = state.copyWith(isMirrored: !state.isMirrored);

  void toggleFullPath() =>
      state = state.copyWith(isFullPathVisible: !state.isFullPathVisible);

  void setPlaybackSpeed(double speed) {
    if (!playbackSpeeds.contains(speed)) return;
    state = state.copyWith(playbackSpeed: speed);
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_takeSnapshot());
    _restoreSnapshot(_undoStack.removeLast());
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_takeSnapshot());
    _restoreSnapshot(_redoStack.removeLast());
  }

  void reset() {
    _undoStack.clear();
    _redoStack.clear();
    state = _createInitialState(ref.read(editorSessionProvider));
  }

  /// 선택한 타구의 점만 바꾼 타구 목록 (타구가 없으면 새 타구 하나)
  List<BallFlight> _flightsWithSelectedPoints(List<TrajectoryPoint> points) {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) return [BallFlight(points: points)];
    return [
      for (final flight in state.flights)
        identical(flight, selectedFlight) ? flight.withPoints(points) : flight,
    ];
  }

  void _replaceSelectedFlightPoints(
    List<TrajectoryPoint> points, {
    required int? selectedPointIndex,
  }) {
    state = state.copyWith(
      flights: _flightsWithSelectedPoints(points),
      selectedFlightIndex: () => state.selectedFlightIndex ?? 0,
      selectedPointIndex: () => selectedPointIndex,
      canUndo: true,
      canRedo: false,
    );
  }

  _EditSnapshot _takeSnapshot() => (
    flights: state.flights,
    selectedFlightIndex: state.selectedFlightIndex,
    style: state.style,
    selectedPresetId: state.selectedPresetId,
  );

  void _recordUndoSnapshot() {
    _undoStack.add(_takeSnapshot());
    if (_undoStack.length > maximumUndoDepth) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _restoreSnapshot(_EditSnapshot snapshot) {
    state = state.copyWith(
      flights: snapshot.flights,
      selectedFlightIndex: () => snapshot.selectedFlightIndex,
      style: snapshot.style,
      selectedPresetId: () => snapshot.selectedPresetId,
      selectedPointIndex: () => null,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
  }

  bool _isValidPointIndex(int index) =>
      index >= 0 && index < state.points.length;

  bool _isSameTime(Duration first, Duration second) =>
      (first - second).inMilliseconds.abs() <= sameTimeToleranceMilliseconds;

  Offset _clampToFrame(Offset normalizedPosition) => Offset(
    normalizedPosition.dx.clamp(0.0, 1.0),
    normalizedPosition.dy.clamp(0.0, 1.0),
  );
}
