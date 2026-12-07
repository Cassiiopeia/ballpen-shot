import 'dart:math' as math;

/// 판정 위치 5가지: 발사 직후, 점 시각 이음매(외삽 시작·가상 구간 경계), 가상 구간 안, 외삽 꼬리 안, 관측 구간
enum HeadSpeedEventLocation {
  launch,
  seam,
  virtualSpan,
  extrapolatedTail,
  observed,
}

/// 속도 판정 한 건: speedIndex 번째 이동(프레임 speedIndex > speedIndex+1)
class HeadSpeedEvent {
  const HeadSpeedEvent({
    required this.speedIndex,
    required this.ratio,
    required this.previousSpeed,
    required this.speed,
    required this.location,
  });

  final int speedIndex;
  final double ratio;
  // 급변: 직전 프레임 속도, 재가속: 그때까지 최저 속도 (px/프레임)
  final double previousSpeed;
  final double speed;
  final HeadSpeedEventLocation location;

  // 발사 직후는 기록만 하고 합격 판정에서 뺌
  bool get isJudged => location != HeadSpeedEventLocation.launch;
}

/// 타구 한 개 검사 결과
class TrajectoryHeadSpeedReport {
  const TrajectoryHeadSpeedReport({
    required this.startTime,
    required this.framesPerSecond,
    required this.speedsPixelsPerFrame,
    required this.apexFrameIndex,
    required this.suddenChanges,
    required this.reaccelerations,
    required this.offscreenFrameCount,
    required this.hasOffscreenReentry,
  });

  final Duration startTime;
  final double framesPerSecond;
  // i번째 = 프레임 i > i+1 이동 거리
  final List<double> speedsPixelsPerFrame;
  final int apexFrameIndex;
  final List<HeadSpeedEvent> suddenChanges;
  final List<HeadSpeedEvent> reaccelerations;
  final int offscreenFrameCount;
  final bool hasOffscreenReentry;

  // 합격 판정 대상: 발사 직후(물리 감속) 밖 급변·재가속 (#133)
  bool get hasViolation => <HeadSpeedEvent>[
    ...suddenChanges,
    ...reaccelerations,
  ].any((HeadSpeedEvent event) => event.isJudged);

  /// 이동 번호 > 그 이동이 끝나는 영상 시각(초)
  double toEventSeconds(HeadSpeedEvent event) =>
      startTime.inMicroseconds / Duration.microsecondsPerSecond +
      (event.speedIndex + 1) / framesPerSecond;

  Map<String, Object?> toJson() => <String, Object?>{
    'frameCount':
        speedsPixelsPerFrame.length + (speedsPixelsPerFrame.isEmpty ? 0 : 1),
    'peakSpeed': speedsPixelsPerFrame.isEmpty
        ? 0
        : speedsPixelsPerFrame.reduce(math.max),
    'apexFrameIndex': apexFrameIndex,
    'suddenChanges': <Map<String, Object?>>[
      for (final HeadSpeedEvent event in suddenChanges) _eventJson(event),
    ],
    'reaccelerations': <Map<String, Object?>>[
      for (final HeadSpeedEvent event in reaccelerations) _eventJson(event),
    ],
    'hasViolation': hasViolation,
    'offscreenFrameCount': offscreenFrameCount,
    'hasOffscreenReentry': hasOffscreenReentry,
    'speeds': <double>[
      for (final double speed in speedsPixelsPerFrame)
        double.parse(speed.toStringAsFixed(2)),
    ],
  };

  Map<String, Object?> _eventJson(HeadSpeedEvent event) => <String, Object?>{
    'seconds': double.parse(toEventSeconds(event).toStringAsFixed(3)),
    'ratio': event.ratio.isFinite
        ? double.parse(event.ratio.toStringAsFixed(2))
        : null,
    'from': double.parse(event.previousSpeed.toStringAsFixed(2)),
    'to': double.parse(event.speed.toStringAsFixed(2)),
    'location': event.location.name,
    'isJudged': event.isJudged,
  };
}
