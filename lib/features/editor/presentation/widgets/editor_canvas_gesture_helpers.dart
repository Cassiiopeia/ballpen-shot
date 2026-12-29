import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/landing_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/landing_knob.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_landing_knob_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 착지 손잡이를 눌렀으면 그 타구를 고르고 착지 점 번호, 아니면 null
int? takeLandingKnobAt(
  WidgetRef ref,
  CanvasViewTransform viewTransform,
  EditorPlayback playback,
  Offset viewportPosition,
) {
  final int? flightIndex = ref.read(landingKnobFlightIndexProvider);
  if (flightIndex == null) return null;
  final BallFlight flight = ref.read(editorProvider).flights[flightIndex];
  // 보이지 않는 손잡이는 잡히지 않음
  if (!playback.isLineComplete(flight)) return null;
  if (!LandingKnobGeometry.isHit(
    flight,
    viewTransform,
    playback.position.value,
    viewportPosition,
  )) {
    return null;
  }
  ref.read(editorProvider.notifier).selectFlight(flightIndex);
  return flight.landingIndex;
}

/// 캔버스 조작 힌트를 띄울 수 있으면 띄우고 true
bool tryShowCanvasHint(
  WidgetRef ref,
  EditorNoticeKind kind, {
  bool isAtTop = false,
}) {
  // 삭제 직후의 되돌리기와 적용 제안을 밀어내지 않음
  if (ref.read(editorNoticeProvider) != null) return false;
  // 착지 안내가 떠 있는 동안은 힌트를 미룸 (본 것으로 치지 않아 뒤에 다시 뜸)
  if (ref.read(landingGuideProvider) &&
      ref.read(landingKnobFlightIndexProvider) != null) {
    return false;
  }
  ref
      .read(editorNoticeProvider.notifier)
      .showInfo(EditorNoticeMessage(kind), isAtTop: isAtTop);
  return true;
}
