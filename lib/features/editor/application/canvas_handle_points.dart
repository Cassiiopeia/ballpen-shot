import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 캔버스 손잡이 자리: 지금 프레임의 화면 좌표, 착지·타깃은 뷰포트 안으로 당긴 자리
List<TrajectoryPoint> canvasHandlePoints({
  required EditorState editorState,
  required CanvasViewTransform viewTransform,
  required Duration displayTime,
  required double edgeMarginPixels,
}) {
  if (EditorTargetEditing.isActive(editorState)) {
    return viewTransform.toHandlePoints(
      EditorTargetEditing.handlePointsAt(editorState, displayTime),
      landingIndex: 0,
      edgeMarginPixels: edgeMarginPixels,
    );
  }
  final BallFlight? flight = editorState.selectedFlight;
  if (flight == null) return const <TrajectoryPoint>[];
  return viewTransform.toHandlePoints(
    flight.pointsInFrameAt(displayTime),
    landingIndex: flight.landingIndex,
    edgeMarginPixels: edgeMarginPixels,
  );
}
