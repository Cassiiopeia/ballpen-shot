import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_bounce.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 착지 뒤 튐 편집: 켜기·지우기, 멈춘 자리 끌기
/// 다른 효과와 같은 PRO 항목: 편집은 누구나, PRO 여부는 저장할 때 물음
mixin EditorBounceActions on Notifier<EditorState> {
  List<BallFlight> flightsWithSelected(BallFlight replacedFlight);

  void recordUndoPoint();

  void selectFlight(int? index);

  /// 튐을 켜고 끌 타구: 선택한 타구, 타구가 하나면 그 타구 (끝이 착지가 아니면 null)
  static BallFlight? findBounceTarget(EditorState editorState) {
    final BallFlight? flight =
        editorState.selectedFlight ??
        (editorState.flights.length == 1 ? editorState.flights.single : null);
    return flight != null && flight.landingIndex != null && flight.isLandingEnd
        ? flight
        : null;
  }

  /// 켜면 진행 방향에 멈춘 자리를 두고, 끄면 멈춘 자리를 지움 (되돌리기 1회)
  void setBounceEnabled({required bool isEnabled}) {
    final BallFlight? target = findBounceTarget(state);
    if (target == null || (target.bounceRestOffset != null) == isEnabled) {
      return;
    }
    // 손잡이는 선택한 타구에만 나옴
    if (state.selectedFlight == null) selectFlight(0);
    recordUndoPoint();
    state = state.copyWith(
      flights: flightsWithSelected(
        target.withBounce(
          isEnabled ? TrajectoryBounce.defaultRestOffset(target.points) : null,
        ),
      ),
    );
  }

  /// 멈춘 자리를 저장 좌표로 옮김 (끌기 중, 되돌리기 기록은 끌기 시작에 1회)
  void moveBounceRest(Offset storedPosition) {
    final BallFlight? flight = state.selectedFlight;
    if (flight == null || flight.bounceRestOffset == null) {
      return;
    }
    state = state.copyWith(
      flights: flightsWithSelected(
        flight.withBounce(
          TrajectoryBounce.clampedRestOffset(
            storedPosition - flight.points.last.position,
          ),
        ),
      ),
    );
  }
}
