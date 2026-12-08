import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

/// 기록 탭 수치 편집: 대상 타구는 EditorState.targetFlightIndex
abstract final class EditorNumberEditing {
  /// 비거리 바꾸기 (null = 지움, 되돌리기 1회)
  static void setCarryDistance(
    EditorNotifier editorNotifier,
    EditorState state,
    FlightDistance? distance,
  ) {
    final int? flightIndex = state.targetFlightIndex;
    if (flightIndex == null) return;
    editorNotifier.replaceFlight(
      flightIndex,
      state.flights[flightIndex].withRecord(carryDistance: () => distance),
      shouldRecordUndo: true,
    );
  }

  /// 대상 타구의 최종 수치가 보이지 않는 시각이면 옮길 시각, 보이거나 보여 줄 값이 없으면 null
  static Duration? revealTimeFor(EditorState state, Duration time) {
    for (final ShotNumberWindow window in ShotNumberWindow.windowsOf(
      state.flights,
      state.overlay.numbers,
    )) {
      if (window.flightIndex == state.targetFlightIndex) {
        return window.revealTimeFor(time);
      }
    }
    return null;
  }
}
