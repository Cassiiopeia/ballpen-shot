import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_point_editing.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 기록 탭 타깃 편집: 기록 탭이 열려 있고 타깃이 보이면 점 손잡이 대신 타깃 손잡이 하나 (끌어서 자리 옮기기)
/// 대상 타구는 EditorState.targetFlightIndex, 자리는 그 타구의 저장 좌표로 기록 (카메라가 움직여도 장면에 고정)
abstract final class EditorTargetEditing {
  /// 타깃 손잡이를 쓰는 상태인지 (기록 탭 열림 + 타깃 켬 + 대상 타구 있음)
  static bool isActive(EditorState state) =>
      state.isOptionSheetOpen &&
      state.selectedTab == EditorTab.record &&
      state.overlay.markers.isTargetVisible &&
      state.targetFlightIndex != null;

  /// time 프레임의 타깃 손잡이 점 (쓰지 않거나 그 시각에 표식이 숨어 있으면 빈 목록)
  static List<TrajectoryPoint> handlePointsAt(
    EditorState state,
    Duration time,
  ) {
    if (!isActive(state)) return const <TrajectoryPoint>[];
    final int flightIndex = state.targetFlightIndex!;
    final BallFlight flight = state.flights[flightIndex];
    final Offset? targetStored = flight.targetStoredPosition;
    final ShotMarkerWindow? window = _windowOf(state, flightIndex);
    if (targetStored == null || !(window?.isVisibleAt(time) ?? false)) {
      return const <TrajectoryPoint>[];
    }
    return <TrajectoryPoint>[
      TrajectoryPoint(
        time: time,
        position: flight.toFramePosition(targetStored, time),
      ),
    ];
  }

  /// 대상 타구 표식이 숨은 시각이면 보이는 구간 시작(페이드 뒤)으로 옮길 시각, 이미 보이면 null
  static Duration? revealTimeFor(EditorState state, Duration time) {
    final int? flightIndex = state.targetFlightIndex;
    if (flightIndex == null || !state.overlay.markers.hasVisibleMarker) {
      return null;
    }
    final ShotMarkerWindow? window = _windowOf(state, flightIndex);
    if (window == null || window.isVisibleAt(time)) return null;
    return (window.start ?? Duration.zero) + OverlayFadeWindow.fadeDuration;
  }

  /// 타깃 끌기 중: displayTime 프레임 화면 좌표(화면 안으로 제한) > 대상 타구 저장 좌표 (되돌리기는 끌기 시작에 1회)
  static void moveTarget(
    EditorNotifier editorNotifier,
    EditorState state,
    Offset framePosition, {
    required Duration displayTime,
  }) {
    final int? flightIndex = state.targetFlightIndex;
    if (flightIndex == null) return;
    final BallFlight flight = state.flights[flightIndex];
    final Offset storedPosition = TrajectoryPointEditing.toStoredPosition(
      flight,
      framePosition,
      displayTime,
    );
    editorNotifier.replaceFlight(
      flightIndex,
      flight.withRecord(targetPosition: () => storedPosition),
      shouldRecordUndo: false,
    );
  }

  /// 착지에 맞추기: 옮긴 자리를 지워 착지 점으로 (되돌리기 1회)
  static void resetTargetToLanding(
    EditorNotifier editorNotifier,
    EditorState state,
  ) {
    final int? flightIndex = state.targetFlightIndex;
    if (flightIndex == null) return;
    editorNotifier.replaceFlight(
      flightIndex,
      state.flights[flightIndex].withRecord(targetPosition: () => null),
      shouldRecordUndo: true,
    );
  }

  /// 타깃 거리 바꾸기 (null = 지움), 입력 중 갱신이면 shouldRecordUndo false
  static void setTargetDistance(
    EditorNotifier editorNotifier,
    EditorState state,
    FlightDistance? distance, {
    required bool shouldRecordUndo,
  }) {
    final int? flightIndex = state.targetFlightIndex;
    if (flightIndex == null) return;
    editorNotifier.replaceFlight(
      flightIndex,
      state.flights[flightIndex].withRecord(targetDistance: () => distance),
      shouldRecordUndo: shouldRecordUndo,
    );
  }

  static ShotMarkerWindow? _windowOf(EditorState state, int flightIndex) {
    for (final ShotMarkerWindow window in ShotMarkerWindow.windowsOf(
      state.flights,
    )) {
      if (window.flightIndex == flightIndex) return window;
    }
    return null;
  }
}
