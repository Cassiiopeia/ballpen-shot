import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_landing_completion.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_prediction_removal.dart';

/// 지운 착지 예측 되살리기 (#371): 자동 결과의 꼬리가 맞으면 바로, 아니면 자동 완성이 다시 예측
abstract final class EditorPredictionActions {
  /// 되살릴 수 있는지: 예측을 지운 타구이고 자동 결과에 꼬리가 있거나 다시 예측할 점이 있음
  static bool canRestore(EditorNotifier editorNotifier, BallFlight? flight) {
    if (flight == null || !flight.isPredictionRemoved) return false;
    final BallFlight restored = _toRestored(editorNotifier, flight);
    return restored.extrapolatedTail != null ||
        FlightLandingCompletion.isEligible(restored);
  }

  /// 선택한 타구의 예측 되살리기 (되돌리기 1회)
  static void restore(EditorNotifier editorNotifier, EditorState editorState) {
    final BallFlight? flight = editorState.selectedFlight;
    if (!canRestore(editorNotifier, flight)) return;
    editorNotifier.replaceFlight(
      editorState.selectedFlightIndex!,
      _toRestored(editorNotifier, flight!),
      shouldRecordUndo: true,
    );
  }

  static BallFlight _toRestored(
    EditorNotifier editorNotifier,
    BallFlight flight,
  ) => TrajectoryPredictionRemoval.restore(
    flight,
    editorNotifier.autoBaseline.of(flight),
  );
}
