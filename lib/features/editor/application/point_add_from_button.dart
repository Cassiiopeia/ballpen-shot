import 'package:flutter/services.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_add_placement.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 점 추가 중의 탭·끌기: 선에 바짝 > 선 위에 놓고 고름, 선 근처 > 누른 자리와 가까운 시각, 멀리 > 지금 장면
/// isDragStart: 선에 바짝 누른 채 끄는 시작 (그 밖에는 아무것도 안 함, 끄는 동안 장면 고정)
/// 반환: 바로 끌 점이 놓인 화면 자리 (선에 바짝이 아니면 null)
Offset? addPointFromButton({
  required EditorNotifier notifier,
  required BallFlight flight,
  required CanvasViewTransform viewTransform,
  required Offset viewportPosition,
  required Duration displayTime,
  required EditorPlayback playback,
  bool isDragStart = false,
  double? videoAspectRatio,
}) {
  final PointAddPlacement placement = PointAddPlacement.resolve(
    flight: flight,
    tapPosition: viewportPosition,
    toViewport: viewTransform.toViewportPosition,
    displayTime: displayTime,
    frameStep: playback.frameStep,
  );
  if (isDragStart && placement.shownLinePosition == null) return null;
  final int? existingPointIndex = placement.existingPointIndex;
  if (existingPointIndex != null) {
    notifier.selectPoint(existingPointIndex);
  } else if (placement.isOnLine) {
    final Offset? shownLinePosition = placement.shownLinePosition;
    notifier.addPointOnLine(
      placement.time,
      viewTransform.toNormalizedPosition(shownLinePosition ?? viewportPosition),
      displayTime,
      isOnShownLine: shownLinePosition != null,
      videoAspectRatio: videoAspectRatio,
    );
  } else {
    notifier.addOrReplacePoint(
      placement.time,
      viewTransform.toNormalizedPosition(viewportPosition),
    );
    notifier.selectPoint(null);
  }
  if (!isDragStart) playback.seekTo(placement.time);
  HapticFeedback.selectionClick();
  return placement.shownLinePosition;
}

/// 지금 장면에 누른 자리로 점 추가 (점 이어 찍기 중이면 선택 없이 다음 장면으로, #313)
void addPointAtCurrentFrame({
  required EditorNotifier notifier,
  required Offset normalizedPosition,
  required bool isPlacingPoints,
  required EditorPlayback playback,
}) {
  final Duration pointTime = playback.position.value;
  notifier.addOrReplacePoint(pointTime, normalizedPosition);
  if (!isPlacingPoints) return;
  notifier.selectPoint(null);
  final Duration nextTime = pointTime + ImpactPickNotifier.placingStep;
  if (nextTime <= playback.videoDuration) playback.seekTo(nextTime);
}
