import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'editor_session.dart';
import 'editor_state.dart';

final editorProvider =
    NotifierProvider.autoDispose<EditorNotifier, EditorState>(
      EditorNotifier.new,
    );

/// 되돌리기 한 단계: 점, 스타일, 프리셋 선택
typedef _EditSnapshot = ({
  List<TrajectoryPoint> points,
  TrajectoryStyle style,
  String? selectedPresetId,
});

/// 편집 상태 변경: 점 추가·이동·삭제, 스타일, 도구 선택, 되돌리기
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
      points: session.content.points,
      style: session.content.style,
      selectedPresetId: session.content.selectedPresetId,
      isMirrored: session.content.isMirrored,
      savedContent: session.content,
    );
  }

  /// 현재 시각에 점 추가, 같은 시각 점이 있으면 위치 교체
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
    state = state.copyWith(
      points: nextPoints,
      selectedPointIndex: () => nextPoints.indexOf(newPoint),
      canUndo: true,
      canRedo: false,
    );
  }

  /// 점 목록 전체 교체 (자동 궤적 적용): 되돌리기 기록 1회, 시간순 정렬, 화면 안으로 제한
  void replacePoints(List<TrajectoryPoint> points) {
    _recordUndoSnapshot();
    final nextPoints = [
      for (final point in points)
        TrajectoryPoint(
          time: point.time,
          position: _clampToFrame(point.position),
        ),
    ]..sort((first, second) => first.time.compareTo(second.time));
    state = state.copyWith(
      points: nextPoints,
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
    state = state.copyWith(points: nextPoints);
  }

  void removePoint(int index) {
    if (!_isValidPointIndex(index)) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      points: List.of(state.points)..removeAt(index),
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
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
  void selectTool(EditorTool tool) {
    state = state.copyWith(
      selectedTool: () => state.selectedTool == tool ? null : tool,
    );
  }

  void toggleMirror() {
    state = state.copyWith(isMirrored: !state.isMirrored);
  }

  void toggleFullPath() {
    state = state.copyWith(isFullPathVisible: !state.isFullPathVisible);
  }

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

  _EditSnapshot _takeSnapshot() => (
    points: state.points,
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
      points: snapshot.points,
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
