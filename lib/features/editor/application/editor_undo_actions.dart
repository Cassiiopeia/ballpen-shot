import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_undo_history.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 되돌리기: 편집 내용 기록 > 되돌리기·다시 실행 > 고른 타구·점 유지
mixin EditorUndoActions on Notifier<EditorState> {
  EditorUndoHistory<EditorEditSnapshot> get undoHistory;

  /// 되돌리기 지점 기록 (이어지는 끌기·입력을 되돌리기 1회로 묶음)
  void recordUndoPoint() {
    recordUndoSnapshot();
    state = state.copyWith(canUndo: true, canRedo: false);
  }

  int get undoDepth => undoHistory.undoDepth;

  /// 자르기 취소: depth 뒤에 쌓인 지점 중 구간만 다른 것을 버림 (취소한 구간이 되돌리기로 살아나지 않게)
  void discardTrimUndoPoints(int depth) {
    undoHistory.discardAbove(
      depth,
      (EditorEditSnapshot snapshot) =>
          listEquals(snapshot.flights, state.flights) &&
          snapshot.style == state.style &&
          snapshot.overlay == state.overlay &&
          snapshot.clipEdit == state.clipEdit,
    );
    state = state.copyWith(canUndo: undoHistory.canUndo);
  }

  void undo() {
    final EditorEditSnapshot? snapshot = undoHistory.takeUndo(_takeSnapshot());
    if (snapshot != null) _restoreSnapshot(snapshot);
  }

  void redo() {
    final EditorEditSnapshot? snapshot = undoHistory.takeRedo(_takeSnapshot());
    if (snapshot != null) _restoreSnapshot(snapshot);
  }

  EditorEditSnapshot _takeSnapshot() => (
    flights: state.flights,
    selectedFlightIndex: state.selectedFlightIndex,
    style: state.style,
    selectedPresetId: state.selectedPresetId,
    overlay: state.overlay,
    trim: state.trim,
    isTrimAuto: state.isTrimAuto,
    clipEdit: state.clipEdit,
  );

  void recordUndoSnapshot() => undoHistory.record(_takeSnapshot());

  void _restoreSnapshot(EditorEditSnapshot snapshot) {
    state = state.copyWith(
      flights: snapshot.flights,
      selectedFlightIndex: () => snapshot.selectedFlightIndex,
      style: snapshot.style,
      selectedPresetId: () => snapshot.selectedPresetId,
      overlay: snapshot.overlay,
      trim: () => snapshot.trim,
      isTrimAuto: snapshot.isTrimAuto,
      clipEdit: snapshot.clipEdit,
      selectedPointIndex: () => _keepSelectedPointIndex(snapshot),
      canUndo: undoHistory.canUndo,
      canRedo: undoHistory.canRedo,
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
}
