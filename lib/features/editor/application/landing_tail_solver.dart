import 'dart:ui';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/editor/application/perspective_landing_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter/foundation.dart';

/// 착지 끌기의 3D 꼬리를 별도 isolate 에서 계산 (#657: 상승 맞춤이 수 초라 화면이 멈춤)
/// 끄는 동안: 직전 3D 결과를 손가락 착지에 맞춰 바로 그림, 없으면 null (호출부가 2D 꼬리)
/// 계산은 한 번에 1건, 그 사이 착지가 바뀌면 마지막 착지만 이어 계산
class LandingTailSolver {
  // 직전 3D 결과를 옮겨 쓰는 착지 차이 상한 (화면 비율): 넘으면 모양이 일그러져 2D 로
  static const double _maximumReusedShift = 0.12;

  /// 새 3D 결과가 온 뒤 호출 (화면 다시 그리기)
  VoidCallback? onSolved;

  PerspectiveFitInput? _input;
  Future<PerspectiveFlight?>? _base;
  Offset? _wantedLanding;
  ({Offset landing, List<TrajectoryPoint>? tail})? _solved;
  bool _isSolving = false;

  /// 상승 맞춤 미리 시작 (대상이 아니거나 같은 타구면 그대로)
  void prepare(BallFlight? flight, double videoAspectRatio) {
    if (flight == null) return;
    final PerspectiveFitInput? input = PerspectiveLandingTail.toEligibleInput(
      flight,
      videoAspectRatio,
    );
    if (input != null) _useInput(input);
  }

  /// storedLanding 까지의 꼬리 점, 아직 3D 결과가 없으면 null (계산은 예약)
  List<TrajectoryPoint>? tailFor(
    BallFlight flight,
    Offset storedLanding,
    double videoAspectRatio,
  ) {
    final PerspectiveFitInput? input = PerspectiveLandingTail.toEligibleInput(
      flight,
      videoAspectRatio,
    );
    if (input == null) return null;
    _useInput(input);
    _wantedLanding = storedLanding;
    _solveNext();
    final solved = _solved;
    final List<TrajectoryPoint>? tail = solved?.tail;
    if (solved == null || tail == null) return null;
    final Offset shift = storedLanding - solved.landing;
    return shift.distance > _maximumReusedShift
        ? null
        : _toShifted(tail, shift);
  }

  void _useInput(PerspectiveFitInput input) {
    final PerspectiveFitInput? current = _input;
    if (current != null && _isSameInput(current, input)) return;
    _input = input;
    _solved = null;
    _wantedLanding = null;
    _base = compute(PerspectiveLandingTail.fitBase, input);
  }

  Future<void> _solveNext() async {
    final Offset? landing = _wantedLanding;
    final PerspectiveFitInput? input = _input;
    if (_isSolving || landing == null || input == null) return;
    if (_solved?.landing == landing) return;
    _isSolving = true;
    try {
      final PerspectiveFlight? base = await _base;
      // 맞춤을 기다리는 동안 손가락이 옮겨 갔으면 지금 착지로
      final Offset target = _wantedLanding ?? landing;
      final List<TrajectoryPoint>? tail = base == null
          ? null
          : await compute(_solve, (base: base, input: input, landing: target));
      if (identical(input, _input)) {
        _solved = (landing: target, tail: tail);
        if (tail != null) onSolved?.call();
      }
    } on Object catch (error) {
      AppLogger.error('landing tail', 'solve failed', error: error);
      if (identical(input, _input)) _solved = (landing: landing, tail: null);
    } finally {
      _isSolving = false;
    }
    await _solveNext();
  }

  static List<TrajectoryPoint>? _solve(
    ({PerspectiveFlight base, PerspectiveFitInput input, Offset landing})
    request,
  ) => PerspectiveLandingTail.solveWithBase(
    request.base,
    request.input,
    request.landing,
  );

  static bool _isSameInput(PerspectiveFitInput a, PerspectiveFitInput b) =>
      a.ballPoint == b.ballPoint &&
      a.frameWidth == b.frameWidth &&
      a.frameHeight == b.frameHeight &&
      listEquals(a.observed, b.observed);

  /// 착지 차이를 꼬리 시간에 따라 smoothstep 으로 더함 (시작 0, 끝 = 손가락 착지)
  static List<TrajectoryPoint> _toShifted(
    List<TrajectoryPoint> tail,
    Offset shift,
  ) {
    if (shift == Offset.zero) return tail;
    final int count = tail.length;
    return <TrajectoryPoint>[
      for (int index = 0; index < count; index++)
        () {
          final double progress = (index + 1) / count;
          final double share = progress * progress * (3 - 2 * progress);
          return TrajectoryPoint(
            time: tail[index].time,
            position: tail[index].position + shift * share,
          );
        }(),
    ];
  }
}
