import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 붙이는 꼬리의 낙하 시간표: 이음새 속도 = 관측 끝 속도, 오를수록 느려지고 내려올수록 빨라짐
abstract final class TrajectoryFallTiming {
  // 시간표를 만드는 경로 분할 수
  static const int probeCount = 40;
  // 출발 속력 하한 (화면 비율/초), 정점 속력 비, 정점 높이 하한
  static const double _minimumSpeed = 0.05;
  static const double _apexSpeedRatio = 0.4;
  static const double _minimumRise = 0.05;

  /// 경로 점별 도달 시간 (초): 이음새 속도 = 관측 끝 속도, 오를수록 느려지고 내려올수록 빨라짐
  static List<double> toSeconds(List<Offset> path, double startSpeed) {
    final double speed = math.max(startSpeed, _minimumSpeed);
    final double rise = math.max(
      _minimumRise,
      path.first.dy - path.map((Offset p) => p.dy).reduce(math.min),
    );
    // 정점 속력이 출발의 _apexSpeedRatio 가 되는 화면 중력
    final double gravity =
        speed * speed * (1 - _apexSpeedRatio * _apexSpeedRatio) / (2 * rise);
    double speedAt(Offset position) => math.sqrt(
      math.max(
        speed * speed * _apexSpeedRatio * _apexSpeedRatio,
        speed * speed + 2 * gravity * (position.dy - path.first.dy),
      ),
    );
    final List<double> seconds = <double>[0];
    for (int index = 1; index < path.length; index++) {
      seconds.add(
        seconds.last +
            (path[index] - path[index - 1]).distance /
                ((speedAt(path[index]) + speedAt(path[index - 1])) / 2),
      );
    }
    return seconds;
  }

  /// 낙하 시간표를 따라 path 위에 stepCount개 점을 놓음 (전체 시간은 tailSeconds)
  static List<TrajectoryPoint> toTailPoints({
    required List<Offset> path,
    required List<double> seconds,
    required Duration startTime,
    required double tailSeconds,
    required int stepCount,
  }) {
    int probe = 1;
    final List<TrajectoryPoint> tailPoints = <TrajectoryPoint>[];
    for (int step = 1; step <= stepCount; step++) {
      // 낙하 시간표에서 같은 시간 비율의 위치
      final double wanted = seconds.last * step / stepCount;
      while (probe < probeCount && seconds[probe] < wanted) {
        probe++;
      }
      final double span = seconds[probe] - seconds[probe - 1];
      tailPoints.add(
        TrajectoryPoint(
          time:
              startTime +
              Duration(
                microseconds:
                    (tailSeconds *
                            step /
                            stepCount *
                            Duration.microsecondsPerSecond)
                        .round(),
              ),
          position: Offset.lerp(
            path[probe - 1],
            path[probe],
            span <= 0 ? 1 : ((wanted - seconds[probe - 1]) / span).clamp(0, 1),
          )!,
        ),
      );
    }
    return tailPoints;
  }
}
