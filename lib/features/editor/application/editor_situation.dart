import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';

/// 영상 아래 타구 줄이 바뀌는 상황 5가지
/// noTrajectory 궤적 없음, noFlightSelected 타구는 있으나 선택 안 함, trajectorySelected 타구 선택(동작 아이콘),
/// editingPoint 점 편집 중, candidateSelected 후보 장면 선택
enum EditorSituation {
  noTrajectory,
  noFlightSelected,
  trajectorySelected,
  editingPoint,
  candidateSelected,
}

/// 편집·분석 상태 > 상황 (우선순위: 후보 선택 > 점 편집 > 타구 선택 > 선택 없음 > 궤적 없음)
EditorSituation resolveEditorSituation({
  required EditorState editorState,
  required AutoTrackState autoTrackState,
}) {
  if (autoTrackState.selectedPossible != null) {
    return EditorSituation.candidateSelected;
  }
  if (editorState.selectedFlight == null) {
    return editorState.hasAnyPoint
        ? EditorSituation.noFlightSelected
        : EditorSituation.noTrajectory;
  }
  if (editorState.points.isEmpty) return EditorSituation.noTrajectory;
  final int? selectedPointIndex = editorState.selectedPointIndex;
  if (selectedPointIndex != null &&
      selectedPointIndex < editorState.points.length) {
    return EditorSituation.editingPoint;
  }
  return EditorSituation.trajectorySelected;
}
