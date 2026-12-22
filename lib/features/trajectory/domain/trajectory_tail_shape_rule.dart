import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_tail_start.dart';

/// 옮긴 착지의 꼬리 모양 판정 (#625): 착지 반대쪽으로 나가지 않음, 관측선을 가로지르지 않음
/// 어기는 3D 결과는 버리고 2D 대체 꼬리를 씀
abstract final class TrajectoryTailShapeRule {
  // 착지 반대쪽 허용 폭: 접선이 만드는 폭에 더하는 여유 (화면 비율)
  static const double _sideTolerance = 0.015;
  // 접선 폭을 재는 상승 높이 (관측 끝 위, 화면 비율)
  static const double _tangentRise = 0.15;
  // 선 표본 수
  static const int _sampleCount = 96;
  // 이음새에서 교차로 보지 않는 관측 선분 수 (같은 점에서 이어지므로)
  static const int _jointSegmentCount = 4;

  /// seen: 관측 점, moved: 꼬리를 다시 그린 타구
  static bool isAcceptable(BallFlight moved, List<TrajectoryPoint> seen) {
    final TrajectoryPoint joint = seen.last;
    final Offset start = joint.position;
    final Offset landing = moved.points.last.position;
    final double direction = landing.dx >= start.dx ? 1 : -1;
    final Offset velocity = TrajectoryTailStart.toEndVelocity(seen);
    final double slope = velocity.dy < 0 ? velocity.dx / -velocity.dy : 0;
    final double allowed =
        math.max(0, -direction * slope * _tangentRise) + _sideTolerance;
    final double from = moved.curve.progressAt(joint.time);
    final List<Offset> observed = _sample(moved, 0, from);
    final List<Offset> tail = _sample(moved, from, 1);
    for (final Offset position in tail) {
      if (-direction * (position.dx - start.dx) > allowed) return false;
    }
    final int observedSegmentCount = observed.length - 1 - _jointSegmentCount;
    for (int tailIndex = 1; tailIndex < tail.length; tailIndex++) {
      for (int index = 0; index < observedSegmentCount; index++) {
        if (_isCrossing(
          tail[tailIndex - 1],
          tail[tailIndex],
          observed[index],
          observed[index + 1],
        )) {
          return false;
        }
      }
    }
    return true;
  }

  static List<Offset> _sample(BallFlight flight, double from, double to) =>
      <Offset>[
        for (int index = 0; index <= _sampleCount; index++)
          flight.curve.positionAtProgress(
            from + (to - from) * index / _sampleCount,
          ),
      ];

  static bool _isCrossing(Offset a, Offset b, Offset c, Offset d) =>
      _toSide(a, b, c) * _toSide(a, b, d) < 0 &&
      _toSide(c, d, a) * _toSide(c, d, b) < 0;

  static double _toSide(Offset from, Offset to, Offset point) =>
      (to.dx - from.dx) * (point.dy - from.dy) -
      (to.dy - from.dy) * (point.dx - from.dx);
}
