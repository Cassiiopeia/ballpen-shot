import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 영상 끝을 넘는 궤적: 남은 길이, 마지막 프레임에 멈춘 채 마저 그리는 시간, 재생 시각 > 그리기 시각
/// 남은 길이가 1.2초 이하면 그대로, 넘으면 1.2초로 압축해 착지까지 보여 줌 (스크러버는 영상 길이 그대로, #84)
/// 페이드 아웃이 켜져 있으면 착지 뒤 지우기가 끝날 때까지 실시간으로 더 멈춰 있음 (#545)
@immutable
class TrajectoryOverrun {
  const TrajectoryOverrun._({
    required this.videoDuration,
    required this.remainingDuration,
    required this.landingHoldDuration,
    required this.holdDuration,
  });

  /// 영상 끝 뒤로 이어지는 궤적 없음
  const TrajectoryOverrun.none()
    : videoDuration = Duration.zero,
      remainingDuration = Duration.zero,
      landingHoldDuration = Duration.zero,
      holdDuration = Duration.zero;

  /// 마지막 프레임에 멈춘 채 그리는 시간 상한
  static const Duration maximumHoldDuration = Duration(milliseconds: 1200);

  /// 편집·저장 공통: 전체 선 보기에서는 지우기 없음
  factory TrajectoryOverrun.ofShot({
    required Iterable<BallFlight> flights,
    required Duration videoDuration,
    required TrajectoryStyle style,
    required bool isFullPathVisible,
  }) => TrajectoryOverrun.measure(
    flights: flights,
    videoDuration: videoDuration,
    isFadeOutEnabled: !isFullPathVisible && style.isFadeOutEnabled,
  );

  /// 타구들 > 영상 끝 뒤 남은 궤적과 지우기 (영상 안에서 시작한 타구만, 없으면 none)
  factory TrajectoryOverrun.measure({
    required Iterable<BallFlight> flights,
    required Duration videoDuration,
    required bool isFadeOutEnabled,
  }) {
    Duration remaining = Duration.zero;
    // 선이 다 지워진 화면까지의 그리기 시각 (페이드 아웃 꺼짐이면 0)
    Duration eraseEndTime = Duration.zero;
    for (final BallFlight flight in flights) {
      if (flight.points.isEmpty || flight.curve.startTime >= videoDuration) {
        continue;
      }
      // 착지 뒤 튐도 영상 끝 뒤에 마저 그림
      final Duration flightRemaining =
          flight.curve.endTime + flight.bounceDuration - videoDuration;
      if (flightRemaining > remaining) remaining = flightRemaining;
      if (!isFadeOutEnabled) continue;
      final Duration flightEraseEndTime =
          TrajectoryFadeOut.eraseEndTime(
            startTime: flight.curve.startTime,
            endTime: flight.curve.endTime,
          ) +
          TrajectoryFadeOut.clearedLookDuration;
      if (flightEraseEndTime > eraseEndTime) eraseEndTime = flightEraseEndTime;
    }
    final Duration landingHold = remaining < maximumHoldDuration
        ? remaining
        : maximumHoldDuration;
    // 착지 뒤 지우기에 남은 시간: 압축 없이 실시간
    final Duration eraseAfterLanding = eraseEndTime - videoDuration - remaining;
    final Duration hold = landingHold + eraseAfterLanding;
    if (remaining <= Duration.zero && hold <= Duration.zero) {
      return const TrajectoryOverrun.none();
    }
    return TrajectoryOverrun._(
      videoDuration: videoDuration,
      remainingDuration: remaining,
      landingHoldDuration: landingHold,
      holdDuration: hold > landingHold ? hold : landingHold,
    );
  }

  final Duration videoDuration;

  // 영상 끝 뒤 궤적의 실제 길이
  final Duration remainingDuration;

  // 마지막 프레임에 멈춘 채 착지까지 그리는 시간
  final Duration landingHoldDuration;

  // 착지 뒤 지우기까지 포함해 멈춰 있는 시간 (0이면 영상 끝 뒤 없음)
  final Duration holdDuration;

  bool get isActive => holdDuration > Duration.zero;

  /// 재생 시각 (0..영상 길이 + 유지 시간) > 그리기 시각
  /// 영상 안은 그대로, 착지까지는 남은 길이에 맞춰 늘림, 착지 뒤 지우기는 실시간
  Duration toDrawTime(Duration playbackTime) {
    if (!isActive || playbackTime <= videoDuration) return playbackTime;
    final Duration playedHold = playbackTime - videoDuration;
    if (playedHold >= landingHoldDuration) {
      final Duration cappedHold = playedHold < holdDuration
          ? playedHold
          : holdDuration;
      return videoDuration +
          remainingDuration +
          (cappedHold - landingHoldDuration);
    }
    return videoDuration +
        Duration(
          microseconds:
              (playedHold.inMicroseconds *
                      remainingDuration.inMicroseconds /
                      landingHoldDuration.inMicroseconds)
                  .round(),
        );
  }

  @override
  bool operator ==(Object other) =>
      other is TrajectoryOverrun &&
      other.videoDuration == videoDuration &&
      other.remainingDuration == remainingDuration &&
      other.holdDuration == holdDuration;

  @override
  int get hashCode =>
      Object.hash(videoDuration, remainingDuration, holdDuration);
}
