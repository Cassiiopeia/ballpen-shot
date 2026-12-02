import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 영상 끝을 넘는 궤적: 남은 길이, 마지막 프레임에 멈춘 채 마저 그리는 시간, 재생 시각 > 그리기 시각
/// 남은 길이가 1.2초 이하면 그대로, 넘으면 1.2초로 압축해 착지까지 보여 줌 (스크러버는 영상 길이 그대로, #84)
@immutable
class TrajectoryOverrun {
  const TrajectoryOverrun._({
    required this.videoDuration,
    required this.remainingDuration,
    required this.holdDuration,
  });

  /// 영상 끝 뒤로 이어지는 궤적 없음
  const TrajectoryOverrun.none()
    : videoDuration = Duration.zero,
      remainingDuration = Duration.zero,
      holdDuration = Duration.zero;

  /// 마지막 프레임에 멈춘 채 그리는 시간 상한
  static const Duration maximumHoldDuration = Duration(milliseconds: 1200);

  /// 타구들 > 영상 끝 뒤 남은 궤적 (영상 안에서 시작한 타구만, 없으면 none)
  factory TrajectoryOverrun.measure({
    required Iterable<BallFlight> flights,
    required Duration videoDuration,
  }) {
    Duration remaining = Duration.zero;
    for (final BallFlight flight in flights) {
      if (flight.points.isEmpty || flight.curve.startTime >= videoDuration) {
        continue;
      }
      final Duration flightRemaining = flight.curve.endTime - videoDuration;
      if (flightRemaining > remaining) remaining = flightRemaining;
    }
    if (remaining <= Duration.zero) return const TrajectoryOverrun.none();
    return TrajectoryOverrun._(
      videoDuration: videoDuration,
      remainingDuration: remaining,
      holdDuration: remaining < maximumHoldDuration
          ? remaining
          : maximumHoldDuration,
    );
  }

  final Duration videoDuration;

  // 영상 끝 뒤 궤적의 실제 길이
  final Duration remainingDuration;

  // 마지막 프레임에 멈춘 채 그리는 시간 (0이면 넘치는 궤적 없음)
  final Duration holdDuration;

  bool get isActive => holdDuration > Duration.zero;

  /// 재생 시각 (0..영상 길이 + 유지 시간) > 그리기 시각: 영상 안은 그대로, 뒤는 남은 길이에 맞춰 늘림
  Duration toDrawTime(Duration playbackTime) {
    if (!isActive || playbackTime <= videoDuration) return playbackTime;
    final Duration playedHold = playbackTime - videoDuration;
    if (playedHold >= holdDuration) return videoDuration + remainingDuration;
    return videoDuration +
        Duration(
          microseconds:
              (playedHold.inMicroseconds *
                      remainingDuration.inMicroseconds /
                      holdDuration.inMicroseconds)
                  .round(),
        );
  }

  @override
  bool operator ==(Object other) =>
      other is TrajectoryOverrun &&
      other.videoDuration == videoDuration &&
      other.remainingDuration == remainingDuration;

  @override
  int get hashCode => Object.hash(videoDuration, remainingDuration);
}
