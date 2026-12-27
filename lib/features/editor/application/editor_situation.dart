import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';

/// 영상 위 타구 줄이 바뀌는 상황 9가지
/// noTrajectory 궤적 없음, noFlightSelected 타구는 있으나 선택 안 함, trajectorySelected 타구 선택(동작 아이콘),
/// editingPoint 점 편집 중, candidateSelected 후보 장면 선택,
/// addingPoint 기존 선에 점 추가 중, pickingImpact 치는 순간 지정, analyzingPickedImpact 고른 순간 분석 중, placingPoints 고른 순간에서 점 이어 찍기 (#313)
enum EditorSituation {
  noTrajectory,
  noFlightSelected,
  trajectorySelected,
  editingPoint,
  addingPoint,
  candidateSelected,
  pickingImpact,
  analyzingPickedImpact,
  placingPoints,
}

/// 편집·분석·고르기 상태 > 상황
/// 우선순위: 후보 선택 > 고른 순간 분석 중 > 치는 순간 지정 > 점 추가 > 점 편집 > 점 이어 찍기 > 타구 선택 > 선택 없음 > 궤적 없음
EditorSituation resolveEditorSituation({
  required EditorState editorState,
  required AutoTrackState autoTrackState,
  ImpactPickState impactPickState = const ImpactPickState(),
  bool isAddingPoint = false,
}) {
  if (autoTrackState.selectedPossible != null) {
    return EditorSituation.candidateSelected;
  }
  if (autoTrackState.isAnalyzingPickedImpact) {
    return EditorSituation.analyzingPickedImpact;
  }
  if (impactPickState.isPicking) return EditorSituation.pickingImpact;
  if (isAddingPoint && editorState.selectedFlight != null) {
    return EditorSituation.addingPoint;
  }
  final int? selectedPointIndex = editorState.selectedPointIndex;
  final bool isEditingPoint =
      editorState.selectedFlight != null &&
      selectedPointIndex != null &&
      selectedPointIndex < editorState.points.length;
  if (isEditingPoint) return EditorSituation.editingPoint;
  if (impactPickState.isPlacingPoints) return EditorSituation.placingPoints;
  if (editorState.selectedFlight == null) {
    return editorState.hasAnyPoint
        ? EditorSituation.noFlightSelected
        : EditorSituation.noTrajectory;
  }
  if (editorState.points.isEmpty) return EditorSituation.noTrajectory;
  return EditorSituation.trajectorySelected;
}
