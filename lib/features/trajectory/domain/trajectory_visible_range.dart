import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 영상 시각 > 보이는 진행 구간 (꼬리 끝 start, 머리 end, 진행률 0..1). 보일 것이 없으면 null
/// 머리: 출발 > 착지 동안 곡선 진행률, 착지 뒤에도 평균 속도로 계속 간다고 보고 꼬리가 따라와 착지점에서 사라짐
/// 페이드 아웃: 착지 뒤 유지 > 출발점부터 그려진 순서대로 지움 (꼬리와 같은 시간축)
abstract final class TrajectoryVisibleRange {
  // 지워지는 중 남은 길이가 이보다 짧으면 숨김 (둥근 끝 점 하나만 남는 프레임 방지)
  static const double minimumRemainingProgress = 0.004;

  // 꼬리 길이 (진행률 기준)
  static const double longTailProgressLength = 0.45;
  static const double shortTailProgressLength = 0.18;

  static ({double start, double end})? at({
    required TrajectoryCurve curve,
    required TrajectoryStyle style,
    required Duration time,
  }) {
    if (curve.isEmpty || time < curve.startTime) return null;
    final double virtualHeadProgress = _virtualHeadProgressAt(curve, time);
    final double tailStart =
        virtualHeadProgress - _tailProgressLengthOf(style.tail);
    final double fadeStart = style.isFadeOutEnabled
        ? _fadeEraseProgressAt(curve, time)
        : 0;
    final double start = math.max(0, math.max(tailStart, fadeStart));
    final double end = math.min(1, virtualHeadProgress);
    if (start > 0 && end - start < minimumRemainingProgress) return null;
    return (start: start, end: end);
  }

  /// 착지 뒤 꼬리가 착지점까지 따라와 사라지는 시간 (전체 유지는 0, 사라지지 않음)
  static Duration tailCatchUpDuration(
    TrajectoryCurve curve,
    TrajectoryTail tail,
  ) {
    if (curve.isEmpty || tail == TrajectoryTail.full) return Duration.zero;
    return Duration(
      microseconds: (_flightMicroseconds(curve) * _tailProgressLengthOf(tail))
          .ceil(),
    );
  }

  static double _tailProgressLengthOf(TrajectoryTail tail) => switch (tail) {
    // 전체 유지: 착지 뒤 머리가 더 가도 꼬리가 출발점에 남음
    TrajectoryTail.full => double.infinity,
    TrajectoryTail.long => longTailProgressLength,
    TrajectoryTail.short => shortTailProgressLength,
  };

  /// 머리 진행률: 착지 전 곡선 진행률, 착지 뒤 1 + 지난 시간 / 비행 시간
  static double _virtualHeadProgressAt(TrajectoryCurve curve, Duration time) {
    if (time <= curve.endTime) return curve.progressAt(time);
    final int flightMicroseconds = _flightMicroseconds(curve);
    return 1 + (time - curve.endTime).inMicroseconds / flightMicroseconds;
  }

  /// 지우는 위치: 유지 뒤 비행을 다시 재생하듯 진행률을 따라감 (지우기 시간은 비행 시간과 상한 중 짧은 쪽)
  static double _fadeEraseProgressAt(TrajectoryCurve curve, Duration time) {
    final Duration eraseStartTime =
        curve.endTime + TrajectoryFadeOut.holdDuration;
    if (time <= eraseStartTime) return 0;
    final int flightMicroseconds = _flightMicroseconds(curve);
    final int eraseMicroseconds = math.max(
      1,
      TrajectoryFadeOut.eraseDuration(
        startTime: curve.startTime,
        endTime: curve.endTime,
      ).inMicroseconds,
    );
    final double eraseRatio =
        (time - eraseStartTime).inMicroseconds / eraseMicroseconds;
    if (eraseRatio >= 1) return 1;
    return curve.progressAt(
      curve.startTime +
          Duration(microseconds: (flightMicroseconds * eraseRatio).round()),
    );
  }

  // 0 나눗셈 방지 (점이 한 시각뿐인 곡선)
  static int _flightMicroseconds(TrajectoryCurve curve) =>
      math.max(1, (curve.endTime - curve.startTime).inMicroseconds);
}
