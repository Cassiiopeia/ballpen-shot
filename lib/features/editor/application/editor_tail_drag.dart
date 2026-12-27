import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/landing_tail_solver.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shaped_line.dart';

/// 착지 점 끌기 (#249, #312, #625): 착지 점 > 꼬리 다시 그림·붙임 (예측 구간 손잡이는 착지만)
/// 끌기 시작 때 타구를 기억해 끌기 중 매번 그 모습에서 다시 계산 (착지·중간 점 공통)
class EditorTailDrag {
  BallFlight? _baseFlight;
  int? _pointIndex;
  BallFlight? _dragStartFlight;
  // 방금 넣은 점을 이어 끄는 중 (끌기가 끝나면 풀림)
  bool isJoinedToAddedPoint = false;

  /// 끌기 시작 때 타구 (끄는 중 아니면 null): 중간 점도 매 이동을 여기서 다시 계산해 누적 없음
  BallFlight? get dragStartFlight => _dragStartFlight;

  // 3D 꼬리 계산 (별도 isolate, 처음 꼬리 없는 타구만), 결과가 오면 refreshed 로 다시 그림
  final LandingTailSolver solver = LandingTailSolver();
  // 마지막 착지 이동: 3D 결과가 늦게 오면 같은 입력으로 다시 그림
  ({BallFlight base, Offset landing, double aspectRatio, BallFlight produced})?
  _lastMove;

  /// 착지 끌기 중인지 (끌기 중 꼬리 점 수가 바뀌어도 끌기 시작 타구 기준으로 계속)
  bool get isLandingDrag => _pointIndex != null;

  /// 끌기 시작: 타구 기억, 착지 점이면 착지 끌기 기준도 기억
  void begin(BallFlight? selectedFlight, int pointIndex) {
    final bool isLandingPoint = pointIndex == selectedFlight?.landingIndex;
    _dragStartFlight = selectedFlight;
    _baseFlight = isLandingPoint ? selectedFlight : null;
    _pointIndex = isLandingPoint ? pointIndex : null;
  }

  /// 착지를 누른 순간: 처음 꼬리가 없는 타구만 상승 맞춤을 미리 시작 (있으면 3D 꼬리를 쓰지 않음)
  void prepare(BallFlight? flight, {required double videoAspectRatio}) {
    final bool hasTail =
        flight != null &&
        (flight.extrapolatedTail?.isExtrapolated(flight.points.last.time) ??
            false);
    if (!hasTail) solver.prepare(flight, videoAspectRatio);
  }

  /// 끌기 끝: 놓은 모양은 그대로 고정 (늦게 온 3D 결과는 버림)
  void end() {
    if (_pointIndex != null) _lastMove = null;
    _dragStartFlight = null;
    isJoinedToAddedPoint = false;
    _baseFlight = null;
    _pointIndex = null;
  }

  /// 착지 점이면 옮긴 타구, 아니면 null (끌기 밖의 이동은 선택한 타구 기준)
  /// videoAspectRatio: 영상 가로/세로 (착지 꼬리 3D 다시 맞춤용)
  BallFlight? moveTo(
    BallFlight? selectedFlight,
    int pointIndex,
    Offset storedPosition, {
    double? videoAspectRatio,
  }) {
    final BallFlight? baseFlight = _baseFlight ?? selectedFlight;
    if (baseFlight == null) return null;
    if ((_pointIndex ?? pointIndex) != baseFlight.landingIndex) return null;
    // 손댄 선의 끝이 예측 구간이면 다시 맞추지 않고 착지 쪽만 휨 (공중에서 끝난 선은 꼬리를 새로 붙임)
    final bool isEndPredicted =
        baseFlight.extrapolatedTail?.isExtrapolated(
          baseFlight.points.last.time,
        ) ??
        false;
    if (baseFlight.shapedLine.isNotEmpty && isEndPredicted) {
      return baseFlight.bentToLanding(
        storedPosition,
        videoAspectRatio: videoAspectRatio,
      );
    }
    if (videoAspectRatio == null) {
      return TrajectoryLandingBend.moveLanding(baseFlight, storedPosition);
    }
    final BallFlight produced = _toMoved(
      baseFlight,
      storedPosition,
      videoAspectRatio,
    );
    _lastMove = (
      base: baseFlight,
      landing: storedPosition,
      aspectRatio: videoAspectRatio,
      produced: produced,
    );
    return produced;
  }

  /// 3D 결과가 온 뒤 다시 그린 타구: 마지막 이동 결과가 아직 그대로일 때만 (그 사이 다른 편집이면 null)
  BallFlight? refreshed(BallFlight? selectedFlight) {
    final move = _lastMove;
    if (move == null || !identical(selectedFlight, move.produced)) return null;
    final BallFlight produced = _toMoved(
      move.base,
      move.landing,
      move.aspectRatio,
    );
    _lastMove = (
      base: move.base,
      landing: move.landing,
      aspectRatio: move.aspectRatio,
      produced: produced,
    );
    return produced;
  }

  BallFlight _toMoved(BallFlight base, Offset landing, double aspectRatio) =>
      TrajectoryLandingBend.moveLanding(
        base,
        landing,
        videoAspectRatio: aspectRatio,
        buildPhysicalTail: (BallFlight flight, Offset storedLanding) =>
            solver.tailFor(flight, storedLanding, aspectRatio),
      );
}
