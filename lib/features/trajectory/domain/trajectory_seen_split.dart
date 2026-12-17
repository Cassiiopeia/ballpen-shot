import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_arc.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 관측 선(길이 균등 표본)에서 예측 구간이 갈라지는 자리: 그 착지까지 자연스럽게 떨어질 수 있는 마지막 자리 (#555)
abstract final class TrajectorySeenSplit {
  // 진행 방향을 재는 표본 칸 수, 남기는 최소 비율
  static const int _directionSampleSpan = 4;
  static const double _minimumRatio = 0.1;
  // 평평한 자리에서 떨어질 때 낙차에 비해 필요한 가로 거리
  static const double _minimumRunPerDrop = 1;

  /// 착지 > 관측 선 중 그릴 비율 (착지에 대해 끝에서부터 연속)
  static double toRatio(List<Offset> seenLine, Offset landing) {
    final int lastIndex = seenLine.length - 1;
    final int firstIndex = (lastIndex * _minimumRatio).ceil();
    double later = _toReach(seenLine, lastIndex, landing);
    if (later >= 0) return 1;
    for (int index = lastIndex - 1; index >= firstIndex; index--) {
      final double reach = _toReach(seenLine, index, landing);
      // 여유가 0이 되는 자리를 두 표본 사이에서 보간
      if (reach >= 0) return (index + reach / (reach - later)) / lastIndex;
      later = reach;
    }
    return firstIndex / lastIndex;
  }

  /// 비율 > 그 자리까지의 선 (끝 점은 표본 사이 보간)
  static List<Offset> toLine(List<Offset> seenLine, double ratio) {
    if (ratio >= 1) return seenLine;
    final double position = ratio * (seenLine.length - 1);
    final int lower = position.floor();
    return <Offset>[
      ...seenLine.take(lower + 1),
      if (position > lower)
        Offset.lerp(seenLine[lower], seenLine[lower + 1], position - lower)!,
    ];
  }

  /// 비율 자리를 지난 시각: 관측 점을 선에서 가장 가까운 자리에 놓고 그 사이를 보간
  static Duration toTime(
    List<Offset> seenLine,
    List<TrajectoryPoint> seenPoints,
    double ratio,
  ) {
    final double wanted = ratio * (seenLine.length - 1);
    int previousIndex = 0;
    Duration previousTime = seenPoints.first.time;
    for (final TrajectoryPoint point in seenPoints.skip(1)) {
      int nearest = previousIndex;
      for (int index = previousIndex + 1; index < seenLine.length; index++) {
        if ((seenLine[index] - point.position).distance <
            (seenLine[nearest] - point.position).distance) {
          nearest = index;
        }
      }
      if (nearest >= wanted && nearest > previousIndex) {
        return previousTime +
            (point.time - previousTime) *
                ((wanted - previousIndex) / (nearest - previousIndex));
      }
      previousIndex = nearest;
      previousTime = point.time;
    }
    return seenPoints.last.time;
  }

  /// 선의 끝 자리와 진행 방향 (단위 벡터, 멈춰 있으면 아래)
  static ({Offset position, Offset direction}) toJoint(List<Offset> line) {
    final Offset step =
        line.last - line[math.max(0, line.length - 1 - _directionSampleSpan)];
    return (
      position: line.last,
      direction: step.distance == 0 ? const Offset(0, 1) : step / step.distance,
    );
  }

  /// index 자리에서 착지까지의 여유 (0 이상 = 닿을 수 있음)
  /// 가파르게 오르던 자리는 어디든, 내려가던 자리는 앞이면서 아래,
  /// 평평한 자리는 앞이면서 접선보다 아래 (중력은 선을 아래로만 굽힘)
  static double _toReach(List<Offset> seenLine, int index, Offset landing) {
    final ({Offset position, Offset direction}) joint = toJoint(
      seenLine.sublist(0, index + 1),
    );
    final Offset direction = joint.direction;
    final Offset toLanding = landing - joint.position;
    final double rising = -direction.dy - TrajectoryLandingArc.fallingDirection;
    if (direction.dy > TrajectoryLandingArc.fallingDirection) {
      final double ahead =
          toLanding.dx * direction.dx + toLanding.dy * direction.dy;
      return math.max(math.min(ahead, toLanding.dy), rising);
    }
    // 평평한 자리: 가로로 앞이고 접선보다 아래
    final double run =
        toLanding.dx * direction.dx.sign -
        math.max(0, toLanding.dy) * _minimumRunPerDrop;
    final double below =
        (direction.dx * toLanding.dy - direction.dy * toLanding.dx) *
        direction.dx.sign;
    return math.max(math.min(run, below), rising);
  }
}
