import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/point_add_placement.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 점 추가 중의 탭: 선을 보고 누르면 그 자리의 시각, 아니면 지금 장면 (길게 누르기는 지금 장면 그대로)
void addPointFromButton({
  required EditorNotifier notifier,
  required BallFlight flight,
  required CanvasViewTransform viewTransform,
  required Offset viewportPosition,
  required Duration displayTime,
  required EditorPlayback playback,
}) {
  final PointAddPlacement placement = PointAddPlacement.resolve(
    flight: flight,
    tapPosition: viewportPosition,
    toViewport: viewTransform.toViewportPosition,
    displayTime: displayTime,
    frameStep: playback.frameStep,
  );
  final int? existingPointIndex = placement.existingPointIndex;
  if (existingPointIndex != null) {
    notifier.selectPoint(existingPointIndex);
  } else if (placement.isOnLine) {
    notifier.addPointOnLine(
      placement.time,
      viewTransform.toNormalizedPosition(viewportPosition),
      displayTime,
    );
  } else {
    notifier.addOrReplacePoint(
      placement.time,
      viewTransform.toNormalizedPosition(viewportPosition),
    );
    notifier.selectPoint(null);
  }
  playback.seekTo(placement.time);
}
