import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_tail_drag.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 착지 끌기의 3D 계산 연결: 미리 시작 > 끌기 끝 > 늦게 온 결과 다시 그리기 (#657)
mixin EditorLandingDragActions on Notifier<EditorState> {
  EditorTailDrag get tailDrag;

  List<BallFlight> flightsWithSelected(BallFlight replacedFlight);

  /// 3D 결과 콜백 연결 (notifier build 에서)
  void attachLandingRedraw() {
    tailDrag.solver.onSolved = _redrawMovedLanding;
    ref.onDispose(() => tailDrag.solver.onSolved = null);
  }

  /// 착지 손잡이를 누른 순간 3D 상승 맞춤을 미리 시작
  void prepareLandingDrag(int index, {required double videoAspectRatio}) {
    if (index != state.selectedFlight?.landingIndex) return;
    tailDrag.prepare(state.selectedFlight, videoAspectRatio: videoAspectRatio);
  }

  /// 착지 점 이동이면 꼬리를 다시 그려 반영 (착지 이동이 아니면 false)
  bool didApplyLandingMove(
    int index,
    Offset storedPosition,
    double? videoAspectRatio,
  ) {
    final BallFlight? moved = tailDrag.moveTo(
      state.selectedFlight,
      index,
      storedPosition,
      videoAspectRatio: videoAspectRatio,
    );
    if (moved == null) return false;
    state = state.copyWith(
      flights: flightsWithSelected(moved),
      selectedPointIndex: () => moved.landingIndex,
    );
    return true;
  }

  /// 드래그 끝: 꼬리 끌기 기억 해제
  void endPointDrag() => tailDrag.end();

  /// 3D 꼬리 계산이 끝남: 마지막 착지 이동을 그 꼬리로 다시 그림 (되돌리기 기록 없음)
  void _redrawMovedLanding() {
    final BallFlight? redrawn = tailDrag.refreshed(state.selectedFlight);
    if (redrawn == null) return;
    state = state.copyWith(
      flights: flightsWithSelected(redrawn),
      selectedPointIndex: state.selectedPointIndex == null
          ? null
          : () => redrawn.landingIndex,
    );
  }
}
