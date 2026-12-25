import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 착지 이동이 만든 끝부분: 고정 구간 뒤에 붙는 점 + 꼬리 정보
final class LandingEnd {
  const LandingEnd({required this.points, required this.tail});

  // 고정 구간 뒤의 점만 (시간순)
  final List<TrajectoryPoint> points;
  final TrajectoryExtrapolatedTail tail;
}

/// 착지 이동 결과 잇기: 앞 점은 항상 원래 타구에서 가져와 착지 계산이 못 바꿈 (#753)
abstract final class TrajectoryLandingJoin {
  /// 옮겨도 안 바뀌는 앞 점 수: 시각 <= 꼬리 시작 (꼬리 없음·지운 예측 = 전부)
  static int observedCountOf(BallFlight base) {
    final TrajectoryExtrapolatedTail? tail = base.extrapolatedTail;
    return tail == null
        ? base.points.length
        : base.points
              .where(
                (TrajectoryPoint point) => !tail.isExtrapolated(point.time),
              )
              .length;
  }

  /// base 앞 점 + end. isEndMovable(끝 점만 옮김)이고 전부 관측이면 마지막 1점만 끝부분
  static BallFlight join(
    BallFlight base,
    LandingEnd end, {
    bool isEndMovable = false,
  }) {
    final int observedCount = observedCountOf(base);
    final int fixedCount = isEndMovable && observedCount == base.points.length
        ? observedCount - 1
        : observedCount;
    // 끝부분 점이 고정 구간에 끼어들지 않는 조건 (끝 점만 옮길 때는 앞 점과 같은 시각 허용)
    bool isAfterFixed(TrajectoryPoint point) {
      if (fixedCount == 0) return true;
      final Duration fixedEnd = base.points[fixedCount - 1].time;
      return point.time > fixedEnd || (isEndMovable && point.time == fixedEnd);
    }

    assert(end.points.every(isAfterFixed), 'landing end overlaps fixed points');
    return base.withPoints(<TrajectoryPoint>[
      ...base.points.take(fixedCount),
      ...end.points.where(isAfterFixed),
    ], replacedTail: end.tail);
  }
}
