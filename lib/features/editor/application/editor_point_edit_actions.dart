import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_tail_drag.dart';
import 'package:ballpen_shot/features/editor/application/editor_undo_actions.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_point_editing.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_prediction_removal.dart';

/// 선택한 타구의 점 편집: 추가·교체, 끌기, 삭제, 선택 (예측 꼬리는 새 점·삭제에 맞춰 걷어 냄)
mixin EditorPointEditActions on Notifier<EditorState>, EditorUndoActions {
  EditorTailDrag get tailDrag;

  List<BallFlight> flightsWithSelected(BallFlight replacedFlight);

  bool didApplyLandingMove(
    int index,
    Offset storedPosition,
    double? videoAspectRatio,
  );

  /// time 시각에 화면 좌표의 점 추가(저장 좌표로 변환), 같은 시각 점이 있으면 위치 교체 (타구가 없으면 새 타구)
  void addOrReplacePoint(Duration time, Offset framePosition) {
    recordUndoSnapshot();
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

  /// 선택한 타구에 점 추가: 누른 장면(displayTime) 좌표를 time 시각의 점으로
  /// isOnShownLine: 그려진 선 위에 놓은 점이라 선은 그대로 두고, 바로 끌 수 있게 고름
  void addPointOnLine(
    Duration time,
    Offset framePosition,
    Duration displayTime, {
    required bool isOnShownLine,
    double? videoAspectRatio,
  }) {
    final BallFlight? flight = state.selectedFlight;
    if (flight == null) return;
    recordUndoSnapshot();
    final TrajectoryPoint point = TrajectoryPoint(
      time: time,
      position: state.toStoredPosition(framePosition, displayTime),
    );
    _replaceSelectedFlight(
      TrajectoryPointEditing.withAddedPoint(
        flight,
        point,
        isOnShownLine: isOnShownLine,
        videoAspectRatio: videoAspectRatio,
      ),
    );
    if (!isOnShownLine) return;
    selectPoint(state.points.indexWhere((kept) => kept.time == time));
  }

  /// 선택한 타구의 점 목록 전체 교체: 되돌리기 기록 1회, 시간순 정렬, 화면 안으로 제한
  void replacePoints(List<TrajectoryPoint> points) {
    recordUndoSnapshot();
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

  /// 방금 넣은 점을 바로 끎: 다음 끌기는 되돌리기를 새로 남기지 않음 (넣기와 끌기는 1번)
  void joinNextDragToAddedPoint() => tailDrag.isJoinedToAddedPoint = true;

  /// 드래그 시작: 되돌리기 기록 1회 + 선택 (착지·꼬리 모양 점이면 끌기 전 타구 기억)
  void beginPointDrag(int index) {
    if (!_isValidPointIndex(index)) return;
    if (!tailDrag.isJoinedToAddedPoint) recordUndoSnapshot();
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
          videoAspectRatio: videoAspectRatio,
        ),
      ),
    );
  }

  /// 점 삭제 (되돌리기 1회), 예측 점이면 예측 구간 전체 (#371)
  void removePoint(int index) {
    if (!_isValidPointIndex(index)) return;
    recordUndoSnapshot();
    final BallFlight? flight = state.selectedFlight;
    if (flight != null &&
        TrajectoryPredictionRemoval.isPredictionPoint(flight, index)) {
      _replaceSelectedFlight(TrajectoryPredictionRemoval.remove(flight));
      return;
    }
    // 착지를 옮긴 선은 처음 선에서 지움 (착지 점 삭제는 옮긴 선 그대로, 손댄 선은 남은 점에서 다시 계산)
    if (flight != null &&
        flight.isLandingMoved &&
        flight.shapedLine.isEmpty &&
        index != flight.landingIndex) {
      _replaceSelectedFlight(
        TrajectoryPointEditing.withoutPoint(flight, index),
      );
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

  /// 선택한 타구의 점만 바꾼 타구 목록 (선택한 타구가 없으면 새 타구를 맨 뒤에 추가)
  List<BallFlight> _flightsWithSelectedPoints(List<TrajectoryPoint> points) {
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight == null) {
      return [...state.flights, BallFlight(points: points)];
    }
    return flightsWithSelected(selectedFlight.withPoints(points));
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

  bool _isValidPointIndex(int index) =>
      index >= 0 && index < state.points.length;
}
