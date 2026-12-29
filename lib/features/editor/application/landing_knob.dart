import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_add_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 착지 손잡이를 붙일 타구 번호: 고른 선(선이 하나면 그 선)
/// 분석이 끝나 마지막 결과가 반영되기 전(초안 선·적용 대기), 편집 모드가 다르거나 착지점이 없으면 null
final landingKnobFlightIndexProvider = Provider.autoDispose<int?>((Ref ref) {
  if (ref.watch(
        autoTrackProvider.select(
          (AutoTrackState state) =>
              state.status == AutoTrackStatus.analyzing ||
              state.status == AutoTrackStatus.awaitingApply,
        ),
      ) ||
      ref.watch(pointAddProvider) ||
      ref.watch(impactPickProvider.select((pick) => pick.isPlacingPoints)) ||
      ref.watch(editorTrimModeProvider.select((trim) => trim.isEditing))) {
    return null;
  }
  return ref.watch(editorProvider.select(LandingKnob.toFlightIndex));
});

/// 착지 손잡이가 지금 화면에 보이는지 (건너뛰기는 손잡이와 함께만)
final landingKnobShownProvider =
    NotifierProvider.autoDispose<LandingKnobShownNotifier, bool>(
      LandingKnobShownNotifier.new,
    );

class LandingKnobShownNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// 손잡이 층이 그린 결과를 알림
  void report({required bool isShown}) => state = isShown;
}

/// 착지 손잡이를 붙일 수 있는 타구 판정
abstract final class LandingKnob {
  static int? toFlightIndex(EditorState state) {
    if (EditorTargetEditing.isActive(state) || !state.isTrajectoryVisible) {
      return null;
    }
    final int? flightIndex =
        state.selectedFlightIndex ?? (state.flights.length == 1 ? 0 : null);
    if (flightIndex == null) return null;
    final BallFlight flight = state.flights[flightIndex];
    final int? landingIndex = flight.landingIndex;
    return landingIndex != null && flight.hasPointHandle(landingIndex)
        ? flightIndex
        : null;
  }
}
