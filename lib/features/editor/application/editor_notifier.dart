import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auto_track/application/auto_track_notifier.dart';
import '../../library/domain/shot_content.dart';
import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_prediction_removal.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'auto_flight_baseline.dart';
import 'editor_draft_shot_actions.dart';
import 'editor_landing_drag_actions.dart';
import 'editor_draft_shot_sync.dart';
import 'editor_shot_setting_actions.dart';
import 'editor_session.dart';
import 'editor_state.dart';
import 'editor_tail_drag.dart';
import 'editor_undo_history.dart';
import 'trajectory_point_editing.dart';

final editorProvider =
    NotifierProvider.autoDispose<EditorNotifier, EditorState>(
      EditorNotifier.new,
    );

/// 편집 상태 변경: 타구 추가·선택·삭제, 선택한 타구의 점 추가·이동·삭제·예측 꼬리 고치기, 착지 자동 완성 반영, 분석 초안 타구, 스타일, 부가 요소, 자르기 구간, 탭 선택, 되돌리기
class EditorNotifier extends Notifier<EditorState>
    with
        EditorDraftShotActions,
        EditorShotSettingActions,
        EditorLandingDragActions {
  // 되돌리기 최대 단계
  static const int maximumUndoDepth = 50;

  static const List<double> playbackSpeeds = [0.25, 0.5, 1.0];

  final EditorUndoHistory<EditorEditSnapshot> _undoHistory =
      EditorUndoHistory<EditorEditSnapshot>(maximumDepth: maximumUndoDepth);

  /// 자동 감지 타구의 원래 모습 ("자동 결과로 복원" 기준)
  final AutoFlightBaseline autoBaseline = AutoFlightBaseline();

  @override
  final EditorTailDrag tailDrag = EditorTailDrag();

  @override
  late final EditorDraftShotSync draftShotSync = EditorDraftShotSync(
    autoBaseline: autoBaseline,
    undoHistory: _undoHistory,
  );

  @override
  EditorState build() {
    _undoHistory.clear();
    attachLandingRedraw();
    listenSelf((_, _) => resolveAutoTrim()); // 타구·선택이 바뀌는 모든 길
    return _createInitialState(ref.watch(editorSessionProvider));
  }

  /// 세션의 편집 내용으로 시작 (그 내용이 변경 여부 비교 기준, 타구는 아무것도 선택하지 않음)
  EditorState _createInitialState(EditorSession session) {
    draftShotSync.clear();
    autoBaseline
      ..clear()
      ..remember(session.content.flights);
    final bool isAutoTrackSupported = ref.read(isAutoTrackSupportedProvider);
    return EditorState(
      flights: session.content.flights,
      style: session.content.style,
      selectedPresetId: session.content.selectedPresetId,
      isMirrored: session.content.isMirrored,
      overlay: session.content.overlay,
      trim: session.content.trim,
      isTrimAuto: session.content.isTrimAuto,
      savedContent: session.content,
      // 시트를 연 채 첫 탭(분석, 분석 못 하는 웹은 프리셋)으로 시작해 영상 크기가 처음부터 일정 (#414)
      selectedTab: isAutoTrackSupported ? EditorTab.analysis : EditorTab.preset,
      isOptionSheetOpen: true,
    );
  }

  /// 저장 안 한 내용이 손대지 않은 자동 분석 결과뿐인지 (스타일·좌우 반전 등 다른 편집 없음, #385)
  bool get hasOnlyUntouchedAutoResults =>
      state.flights.isNotEmpty &&
      state.flights.every(
        (BallFlight flight) =>
            autoBaseline.of(flight) != null && !autoBaseline.isEdited(flight),
      ) &&
      state.currentContent
          .copyWith(flights: state.savedContent.flights)
          .hasSameEditAs(state.savedContent);

  /// 현재 시각 화면 좌표에 점 추가(저장 좌표로 변환), 같은 시각 점이 있으면 위치 교체 (타구가 없으면 새 타구)
  void addOrReplacePoint(Duration time, Offset framePosition) {
    _recordUndoSnapshot();
    _removeAutoTailBefore(time);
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

  /// 자동 예측 꼬리 뒤 시각에 점을 찍으면 꼬리를 먼저 걷어 냄 (#326, 찍은 점이 새 관측 끝 > 다시 예측)
  void _removeAutoTailBefore(Duration time) {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (!(selectedFlight?.extrapolatedTail?.isExtrapolated(time) ?? false)) {
      return;
    }
    final BallFlight strippedFlight = selectedFlight!.withoutAutoTail();
    if (identical(strippedFlight, selectedFlight)) return;
    state = state.copyWith(flights: flightsWithSelected(strippedFlight));
  }

  /// 자동 예측으로 착지까지 이은 타구로 교체 (#326, 되돌리기 기록·변경 표시 없음)
  /// 저장 기준·자동 결과 기준에 같은 타구가 있으면 함께 바꿈, 범위를 벗어난 선택 점은 해제
  void applyCompletedFlight(BallFlight before, BallFlight after) {
    if (before == after || !state.flights.contains(before)) return;
    autoBaseline.replaceIfUnchanged(before, after);
    final int? selectedPointIndex = state.selectedPointIndex;
    final bool isSelectionInTail =
        state.selectedFlight == before &&
        (selectedPointIndex ?? 0) >= before.observedPoints.length;
    state = state.copyWith(
      flights: ShotContent.replaceFlight(state.flights, before, after),
      savedContent: state.savedContent.copyWith(
        flights: ShotContent.replaceFlight(
          state.savedContent.flights,
          before,
          after,
        ),
      ),
      selectedPointIndex: () => isSelectionInTail ? null : selectedPointIndex,
    );
  }

  /// 타구 여러 개를 한 번에 추가 (자동 감지 결과 적용): 되돌리기 기록 1회
  /// 점이 없는 기존 타구는 버리고, 전체를 임팩트 시각순으로 정렬 (shouldSelectAdded면 추가한 첫 타구를 선택)
  @override
  void addFlights(
    List<BallFlight> addedFlights, {
    bool shouldSelectAdded = true,
  }) {
    if (addedFlights.isEmpty) return;
    _recordUndoSnapshot();
    autoBaseline.remember(addedFlights);
    final nextFlights = EditorDraftShotSync.sortByMarkerTime([
      for (final flight in state.flights)
        if (flight.points.isNotEmpty) flight,
      ...addedFlights,
    ]);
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
  @override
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

  /// 선택한 타구를 자동 감지 때 모습(점·외삽 꼬리)으로 되돌림 (편집에서 붙인 착지 꼬리도 걷어 냄, 점이 그대로면 그대로)
  /// 타깃 자리·거리·비거리는 점 편집이 아니라 그대로 둠
  void restoreSelectedFlightToAuto() {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) return;
    final BallFlight? original = autoBaseline.originalIfEdited(selectedFlight);
    if (original == null) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      flights: flightsWithSelected(
        original.withRecord(
          targetPosition: () => selectedFlight.targetPosition,
          targetDistance: () => selectedFlight.targetDistance,
          carryDistance: () => selectedFlight.carryDistance,
        ),
      ),
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 드래그 시작: 되돌리기 기록 1회 + 선택 (착지·꼬리 모양 점이면 끌기 전 타구 기억)
  void beginPointDrag(int index) {
    if (!_isValidPointIndex(index)) return;
    _recordUndoSnapshot();
    tailDrag.begin(state.selectedFlight, index);
    state = state.copyWith(
      selectedPointIndex: () => index,
      canUndo: true,
      canRedo: false,
    );
  }

  /// 드래그 중 위치 갱신: displayTime(없으면 점 시각) 화면 좌표 > 저장 좌표 (되돌리기 기록 없음)
  /// 착지 점: 꼬리를 다시 그리거나 붙임 (#249, #312, #625), videoAspectRatio(영상 가로/세로)는 3D 다시 맞춤용
  void movePoint(
    int index,
    Offset framePosition, {
    Duration? displayTime,
    double? videoAspectRatio,
  }) {
    // 착지 끌기는 다시 그린 꼬리의 점 수가 줄어 끄는 번호가 범위를 벗어나도 계속 (#625)
    final bool isValidIndex = _isValidPointIndex(index);
    if (!isValidIndex && !tailDrag.isLandingDrag) return;
    final List<TrajectoryPoint> points = state.points;
    final Duration pointTime =
        points[isValidIndex ? index : points.length - 1].time;
    final Offset storedPosition = state.toStoredPosition(
      framePosition,
      displayTime ?? pointTime,
    );
    if (didApplyLandingMove(index, storedPosition, videoAspectRatio)) return;
    if (!isValidIndex) return;
    final BallFlight? draggedFlight =
        tailDrag.dragStartFlight ?? state.selectedFlight;
    if (draggedFlight == null) return;
    state = state.copyWith(
      flights: flightsWithSelected(
        TrajectoryPointEditing.withDraggedPoint(
          draggedFlight,
          index,
          storedPosition,
        ),
      ),
    );
  }

  /// 점 삭제 (되돌리기 1회), 예측 점이면 예측 구간 전체 (#371)
  void removePoint(int index) {
    if (!_isValidPointIndex(index)) return;
    _recordUndoSnapshot();
    final BallFlight? flight = state.selectedFlight;
    if (flight != null &&
        TrajectoryPredictionRemoval.isPredictionPoint(flight, index)) {
      _replaceSelectedFlight(TrajectoryPredictionRemoval.remove(flight));
      return;
    }
    _replaceSelectedFlightPoints(
      List.of(state.points)..removeAt(index),
      selectedPointIndex: null,
    );
  }

  /// 점 위 삭제(X) 표시 (길게 누른 점, 선택·타구가 바뀌면 사라짐)
  void showPointRemoveBadge() =>
      state = state.copyWith(isPointRemoveBadgeShown: true);

  void selectPoint(int? index) {
    if (index != null && !_isValidPointIndex(index)) return;
    state = state.copyWith(selectedPointIndex: () => index);
  }

  void applyPreset(TrajectoryPreset preset) {
    if (state.selectedPresetId == preset.id) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      style: preset.styleKeepingUserChoices(state.style),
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

  /// 타구 하나 교체 (타깃 자리·거리, 비거리), shouldRecordUndo: 끌기 중 갱신이면 false (시작에 recordUndoPoint 1회)
  void replaceFlight(
    int flightIndex,
    BallFlight replacedFlight, {
    required bool shouldRecordUndo,
  }) {
    if (flightIndex < 0 || flightIndex >= state.flights.length) return;
    if (state.flights[flightIndex] == replacedFlight) return;
    if (shouldRecordUndo) recordUndoPoint();
    state = state.copyWith(
      flights: List<BallFlight>.of(state.flights)
        ..[flightIndex] = replacedFlight,
    );
  }

  /// 되돌리기 지점 기록 (이어지는 끌기·입력을 되돌리기 1회로 묶음)
  @override
  void recordUndoPoint() {
    _recordUndoSnapshot();
    state = state.copyWith(canUndo: true, canRedo: false);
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

  void toggleTrajectoryVisibility() =>
      state = state.copyWith(isTrajectoryVisible: !state.isTrajectoryVisible);

  void toggleFullPath() =>
      state = state.copyWith(isFullPathVisible: !state.isFullPathVisible);

  void setPlaybackSpeed(double speed) {
    if (!playbackSpeeds.contains(speed)) return;
    state = state.copyWith(playbackSpeed: speed);
  }

  /// 속도 버튼: 누를 때마다 한 단계 느리게 (1x > 0.5x > 0.25x > 1x)
  void cyclePlaybackSpeed() => setPlaybackSpeed(
    playbackSpeeds[(playbackSpeeds.indexOf(state.playbackSpeed) - 1) %
        playbackSpeeds.length],
  );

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
  List<BallFlight> _flightsWithSelectedPoints(List<TrajectoryPoint> points) {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) {
      return [...state.flights, BallFlight(points: points)];
    }
    return flightsWithSelected(selectedFlight.withPoints(points));
  }

  /// 선택한 타구를 replacedFlight로 바꾼 타구 목록
  @override
  List<BallFlight> flightsWithSelected(BallFlight replacedFlight) {
    final BallFlight? selectedFlight = state.selectedFlight;
    return [
      for (final flight in state.flights)
        identical(flight, selectedFlight) ? replacedFlight : flight,
    ];
  }

  /// 선택한 타구 교체 > 점 선택 해제
  void _replaceSelectedFlight(BallFlight replacedFlight) {
    state = state.copyWith(
      flights: flightsWithSelected(replacedFlight),
      selectedPointIndex: () => null,
      canUndo: true,
      canRedo: false,
    );
  }

  void _replaceSelectedFlightPoints(
    List<TrajectoryPoint> points, {
    required int? selectedPointIndex,
  }) {
    state = state.copyWith(
      flights: _flightsWithSelectedPoints(points),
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
    overlay: state.overlay,
    trim: state.trim,
    isTrimAuto: state.isTrimAuto,
  );

  void _recordUndoSnapshot() => _undoHistory.record(_takeSnapshot());

  void _restoreSnapshot(EditorEditSnapshot snapshot) {
    state = state.copyWith(
      flights: snapshot.flights,
      selectedFlightIndex: () => snapshot.selectedFlightIndex,
      style: snapshot.style,
      selectedPresetId: () => snapshot.selectedPresetId,
      overlay: snapshot.overlay,
      trim: () => snapshot.trim,
      isTrimAuto: snapshot.isTrimAuto,
      selectedPointIndex: () => _keepSelectedPointIndex(snapshot),
      canUndo: _undoHistory.canUndo,
      canRedo: _undoHistory.canRedo,
    );
  }

  /// 되돌린 뒤에도 점 선택 유지: 되돌린 타구의 그 번호에 손잡이가 있을 때만 (없으면 해제)
  int? _keepSelectedPointIndex(EditorEditSnapshot snapshot) {
    final int? pointIndex = state.selectedPointIndex;
    final int? flightIndex = snapshot.selectedFlightIndex;
    if (pointIndex == null ||
        flightIndex == null ||
        flightIndex >= snapshot.flights.length) {
      return null;
    }
    final BallFlight flight = snapshot.flights[flightIndex];
    return pointIndex < flight.points.length &&
            flight.hasPointHandle(pointIndex)
        ? pointIndex
        : null;
  }

  bool _isValidPointIndex(int index) =>
      index >= 0 && index < state.points.length;
}
