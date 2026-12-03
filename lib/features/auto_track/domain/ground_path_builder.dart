import 'dart:math' as math;

import 'flight_trace.dart';
import 'impact_candidate.dart';

/// 땅볼 초안: 공 위치 > 추적에서 실제로 잡힌 경로 그대로 > 마지막 방향으로 마찰 감속 외삽(짧게)
abstract final class GroundPathBuilder {
  // 초안에 넣는 추적 점 수 상한 (처음과 마지막 포함, 고르게)
  static const int maximumPathPointCount = 24;
  // 마지막 속도를 재는 점 수
  static const int velocitySampleCount = 5;
  // 마찰 감속: 속도가 1/e로 주는 시간, 외삽 길이 (초), 외삽 점 수
  static const double frictionSeconds = 0.25;
  static const double rollOutSeconds = 0.5;
  static const int rollOutPointCount = 3;

  /// trace: 잡힌 점이 2개 이상
  static List<TimedScreenPoint> build({
    required FlightTrace trace,
    required TimedScreenPoint ballPoint,
    required double frameSeconds,
  }) {
    final List<TimedScreenPoint> found = <TimedScreenPoint>[
      for (final TrackedFrame frame in trace.frames)
        if (frame.isFound) frame.position,
    ];
    return <TimedScreenPoint>[
      (
        timeSeconds: found.first.timeSeconds - frameSeconds,
        x: ballPoint.x,
        y: ballPoint.y,
      ),
      ..._pickSpread(found),
      ..._rollOut(found),
    ];
  }

  static List<TimedScreenPoint> _pickSpread(List<TimedScreenPoint> points) {
    if (points.length <= maximumPathPointCount) return points;
    return <TimedScreenPoint>[
      for (int pick = 0; pick < maximumPathPointCount; pick++)
        points[(pick * (points.length - 1) / (maximumPathPointCount - 1))
            .round()],
    ];
  }

  /// 마지막 속도 v > t초 뒤 이동 거리 v * tau * (1 - e^(-t / tau))
  static List<TimedScreenPoint> _rollOut(List<TimedScreenPoint> found) {
    final TimedScreenPoint last = found.last;
    final TimedScreenPoint earlier =
        found[math.max(0, found.length - velocitySampleCount)];
    final double seconds = last.timeSeconds - earlier.timeSeconds;
    if (seconds <= 0) return const <TimedScreenPoint>[];
    final double velocityX = (last.x - earlier.x) / seconds;
    // 내려오던 공은 착지 높이에서 옆으로만 구름 (화면 y는 아래가 +)
    final double velocityY = math.min(0, (last.y - earlier.y) / seconds);
    return <TimedScreenPoint>[
      for (int step = 1; step <= rollOutPointCount; step++)
        _pointAfter(
          last,
          velocityX,
          velocityY,
          rollOutSeconds * step / rollOutPointCount,
        ),
    ];
  }

  static TimedScreenPoint _pointAfter(
    TimedScreenPoint last,
    double velocityX,
    double velocityY,
    double elapsedSeconds,
  ) {
    final double reachSeconds =
        frictionSeconds * (1 - math.exp(-elapsedSeconds / frictionSeconds));
    return (
      timeSeconds: last.timeSeconds + elapsedSeconds,
      x: last.x + velocityX * reachSeconds,
      y: last.y + velocityY * reachSeconds,
    );
  }
}
