import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 겹침 그림 한 장이 영상 위에 보이는 구간과, 그림을 그릴 때 쓰는 재생 시각
@immutable
class OverlayFrameSlot {
  const OverlayFrameSlot({
    required this.startTime,
    required this.endTime,
    required this.sampleTime,
  });

  final Duration startTime;
  final Duration endTime;

  /// 편집 화면의 궤적 그리기에 넘기는 영상 시각
  final Duration sampleTime;

  @override
  bool operator ==(Object other) =>
      other is OverlayFrameSlot &&
      other.startTime == startTime &&
      other.endTime == endTime &&
      other.sampleTime == sampleTime;

  @override
  int get hashCode => Object.hash(startTime, endTime, sampleTime);
}

/// 내보내기 계획: 궤적이 움직이는 구간만 일정 간격으로 나눈 겹침 그림 구간 목록
/// 구간 3종류: 움직임 구간(간격마다 한 장), 마지막 점 이후 유지 구간(페이드 아웃 꺼짐), 전체 경로 고정 구간
@immutable
class VideoExportPlan {
  const VideoExportPlan._(this.slots);

  /// 겹침 그림 초당 장수 상한 (영상 프레임률이 더 낮으면 그 값)
  static const double maximumOverlayFramesPerSecond = 30;

  /// 겹침 그림 최대 장수 (긴 구간은 간격을 넓혀 맞춤)
  static const int maximumOverlayFrameCount = 300;

  /// 겹침 그림 없음 (궤적을 입히지 않는 저장)
  static const VideoExportPlan empty = VideoExportPlan._(<OverlayFrameSlot>[]);

  final List<OverlayFrameSlot> slots;

  bool get isEmpty => slots.isEmpty;

  /// 타구·스타일·영상 길이·배속 > 구간 목록 (그릴 궤적이 없으면 빈 계획)
  /// 배속이 느리면 구간의 보이는 시간만 출력 영상 시간으로 늘어남 (그림 시각은 원본 시각 그대로)
  factory VideoExportPlan.build({
    required List<BallFlight> flights,
    required TrajectoryStyle style,
    required bool isFullPathVisible,
    required Duration videoDuration,
    required double videoFramesPerSecond,
    required Duration fadeOutDuration,
    double playbackSpeedFactor = 1,
  }) {
    final VideoExportPlan sourcePlan = VideoExportPlan._build(
      flights: flights,
      style: style,
      isFullPathVisible: isFullPathVisible,
      videoDuration: videoDuration,
      videoFramesPerSecond: videoFramesPerSecond,
      fadeOutDuration: fadeOutDuration,
    );
    if (playbackSpeedFactor == 1) return sourcePlan;
    Duration toOutputTime(Duration sourceTime) => Duration(
      microseconds: (sourceTime.inMicroseconds / playbackSpeedFactor).round(),
    );
    return VideoExportPlan._(<OverlayFrameSlot>[
      for (final OverlayFrameSlot slot in sourcePlan.slots)
        OverlayFrameSlot(
          startTime: toOutputTime(slot.startTime),
          endTime: toOutputTime(slot.endTime),
          sampleTime: slot.sampleTime,
        ),
    ]);
  }

  factory VideoExportPlan._build({
    required List<BallFlight> flights,
    required TrajectoryStyle style,
    required bool isFullPathVisible,
    required Duration videoDuration,
    required double videoFramesPerSecond,
    required Duration fadeOutDuration,
  }) {
    final List<BallFlight> drawnFlights = <BallFlight>[
      for (final BallFlight flight in flights)
        if (flight.points.isNotEmpty) flight,
    ];
    if (drawnFlights.isEmpty || videoDuration <= Duration.zero) {
      return const VideoExportPlan._(<OverlayFrameSlot>[]);
    }
    // 전체 경로 고정: 시각과 무관하게 같은 그림 한 장
    if (isFullPathVisible) {
      return VideoExportPlan._(<OverlayFrameSlot>[
        OverlayFrameSlot(
          startTime: Duration.zero,
          endTime: videoDuration,
          sampleTime: Duration.zero,
        ),
      ]);
    }
    final Duration firstStartTime = _earliest(
      drawnFlights.map((BallFlight flight) => flight.curve.startTime),
    );
    final Duration lastEndTime = _latest(
      drawnFlights.map((BallFlight flight) => flight.curve.endTime),
    );
    if (firstStartTime >= videoDuration) {
      return const VideoExportPlan._(<OverlayFrameSlot>[]);
    }
    final Duration movingEndTime = _min(
      style.isFadeOutEnabled ? lastEndTime + fadeOutDuration : lastEndTime,
      videoDuration,
    );
    return VideoExportPlan._(<OverlayFrameSlot>[
      ..._buildMovingSlots(
        firstStartTime: firstStartTime,
        movingEndTime: movingEndTime,
        videoFramesPerSecond: videoFramesPerSecond,
      ),
      // 페이드 아웃이 없으면 마지막 모습이 영상 끝까지 남음
      if (!style.isFadeOutEnabled && movingEndTime < videoDuration)
        OverlayFrameSlot(
          startTime: movingEndTime,
          endTime: videoDuration,
          sampleTime: lastEndTime,
        ),
    ]);
  }

  /// 움직임 구간 > 같은 간격 구간들 (간격 = 프레임 간격, 최대 장수를 넘으면 넓힘)
  static List<OverlayFrameSlot> _buildMovingSlots({
    required Duration firstStartTime,
    required Duration movingEndTime,
    required double videoFramesPerSecond,
  }) {
    final Duration movingSpan = movingEndTime - firstStartTime;
    if (movingSpan <= Duration.zero) return const <OverlayFrameSlot>[];
    final double overlayFramesPerSecond =
        videoFramesPerSecond > 0 &&
            videoFramesPerSecond < maximumOverlayFramesPerSecond
        ? videoFramesPerSecond
        : maximumOverlayFramesPerSecond;
    final int intervalMicroseconds = _max(
      Duration(
        microseconds: (Duration.microsecondsPerSecond / overlayFramesPerSecond)
            .round(),
      ),
      Duration(
        microseconds: (movingSpan.inMicroseconds / maximumOverlayFrameCount)
            .ceil(),
      ),
    ).inMicroseconds;
    final List<OverlayFrameSlot> slots = <OverlayFrameSlot>[];
    for (
      int offsetMicroseconds = 0;
      offsetMicroseconds < movingSpan.inMicroseconds;
      offsetMicroseconds += intervalMicroseconds
    ) {
      final Duration startTime =
          firstStartTime + Duration(microseconds: offsetMicroseconds);
      final Duration endTime = _min(
        startTime + Duration(microseconds: intervalMicroseconds),
        movingEndTime,
      );
      slots.add(
        OverlayFrameSlot(
          startTime: startTime,
          endTime: endTime,
          // 구간 가운데 시각: 보이는 동안의 평균 모습
          sampleTime: startTime + (endTime - startTime) ~/ 2,
        ),
      );
    }
    return slots;
  }

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;

  static Duration _earliest(Iterable<Duration> times) => times.reduce(_min);

  static Duration _latest(Iterable<Duration> times) => times.reduce(_max);
}
