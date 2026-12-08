import 'package:ballpen_shot/features/editor/application/editor_state.dart';

/// 빈 곳(선·점이 없는 자리)을 눌렀을 때 할 일: 없음, 선택 해제, 점 추가, 착지 옮기기
enum CanvasEmptySpaceAction {
  none,
  deselectFlight,
  addPoint,
  moveLanding;

  /// 화면이 먼저 쓰는 빈 곳 탭(두 번 탭 몰입·시트 닫기)보다 편집이 앞서는지: 점 추가, 착지 옮기기
  bool get isEditFirst => this == addPoint || this == moveLanding;

  /// 빈 곳 짧게 누르기
  /// 착지 점 선택 중 > 착지를 그 자리로, 점 이어 찍기 중(#313) 타구 선택 > 점 추가, 점 있는 타구 선택 중 > 선택 해제, 선택 없고 타구도 없음 또는 빈 타구 선택 중 > 점 추가, 그 외(타구는 있는데 선택 안 함) > 없음
  static CanvasEmptySpaceAction resolveTap(
    EditorState editorState, {
    bool isPlacingPoints = false,
  }) {
    final int? landingIndex = editorState.selectedFlight?.landingIndex;
    if (landingIndex != null &&
        editorState.selectedPointIndex == landingIndex) {
      return CanvasEmptySpaceAction.moveLanding;
    }
    final bool isFlightSelected = editorState.selectedFlight != null;
    if (isFlightSelected && isPlacingPoints) {
      return CanvasEmptySpaceAction.addPoint;
    }
    if (isFlightSelected && editorState.points.isNotEmpty) {
      return CanvasEmptySpaceAction.deselectFlight;
    }
    return isFlightSelected || !editorState.hasAnyPoint
        ? CanvasEmptySpaceAction.addPoint
        : CanvasEmptySpaceAction.none;
  }

  /// 빈 곳 오래 누르기: 타구를 선택 중이거나 타구가 하나도 없으면 점 추가, 그 외 없음 (선택 해제는 하지 않음)
  static CanvasEmptySpaceAction resolveLongPress(EditorState editorState) {
    return editorState.selectedFlight != null || !editorState.hasAnyPoint
        ? CanvasEmptySpaceAction.addPoint
        : CanvasEmptySpaceAction.none;
  }
}
