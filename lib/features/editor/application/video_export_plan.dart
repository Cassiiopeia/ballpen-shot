import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';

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
/// 카메라 움직임이 있는 타구는 그 표본 구간 동안 선이 장면을 따라 움직이므로 움직임 구간에 포함 (#135)
/// 영상 끝을 넘는 궤적은 마지막 프레임을 lastFrameHoldDuration만큼 늘려 붙인 구간까지 계획에 포함 (#84)
@immutable
class VideoExportPlan {
  const VideoExportPlan._(
    this.slots, {
    this.lastFrameHoldDuration = Duration.zero,
  });

  /// 겹침 그림 초당 장수 상한 (영상 프레임률이 더 낮으면 그 값)
  static const double maximumOverlayFramesPerSecond = 30;

  /// 겹침 그림 최대 장수 (긴 구간은 간격을 넓혀 맞춤)
  static const int maximumOverlayFrameCount = 300;

  /// 겹침 그림 없음 (궤적을 입히지 않는 저장)
  static const VideoExportPlan empty = VideoExportPlan._(<OverlayFrameSlot>[]);

  final List<OverlayFrameSlot> slots;

  /// 영상 끝 뒤에 마지막 프레임을 늘려 붙일 시간 (출력 영상 시간, 없으면 0)
  final Duration lastFrameHoldDuration;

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
    ], lastFrameHoldDuration: toOutputTime(sourcePlan.lastFrameHoldDuration));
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
    // 영상 끝 뒤 남은 궤적: 마지막 프레임에 멈춘 채 마저 그림
    final TrajectoryOverrun overrun = TrajectoryOverrun.measure(
      flights: drawnFlights,
      videoDuration: videoDuration,
    );
    final Duration totalDuration = videoDuration + overrun.holdDuration;
    final ({Duration start, Duration end})? cameraSpan = _cameraMotionSpan(
      drawnFlights,
      totalDuration,
    );
    if (isFullPathVisible) {
      return VideoExportPlan._(
        _buildFullPathSlots(
          cameraSpan: cameraSpan,
          totalDuration: totalDuration,
          videoFramesPerSecond: videoFramesPerSecond,
          overrun: overrun,
        ),
        lastFrameHoldDuration: overrun.holdDuration,
      );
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
    // 재생 시각 기준 궤적이 끝나는 때 (영상 끝을 넘으면 유지 구간 끝)
    final Duration playbackEndTime = lastEndTime > videoDuration
        ? totalDuration
        : lastEndTime;
    final Duration lineEndTime = _min(
      playbackEndTime +
          _changeAfterLandingOf(drawnFlights, style, fadeOutDuration),
      totalDuration,
    );
    // 끝 모습이 남는지: 꼬리 전체 유지 + 페이드 아웃 꺼짐일 때만
    final bool isLastLookKept =
        !style.isFadeOutEnabled && style.tail == TrajectoryTail.full;
    // 페이드 아웃이 없으면 선이 남아 있는 동안 카메라 움직임 끝까지 움직임 구간
    final Duration movingEndTime = isLastLookKept && cameraSpan != null
        ? _max(lineEndTime, cameraSpan.end)
        : lineEndTime;
    return VideoExportPlan._(<OverlayFrameSlot>[
      ..._buildMovingSlots(
        firstStartTime: firstStartTime,
        movingEndTime: movingEndTime,
        videoFramesPerSecond: videoFramesPerSecond,
        overrun: overrun,
      ),
      // 끝 모습이 남으면 영상 끝까지 그 모습
      if (isLastLookKept && movingEndTime < totalDuration)
        OverlayFrameSlot(
          startTime: movingEndTime,
          endTime: totalDuration,
          sampleTime: _max(lastEndTime, movingEndTime),
        ),
    ], lastFrameHoldDuration: overrun.holdDuration);
  }

  /// 전체 경로 고정: 카메라 움직임이 없으면 같은 그림 한 장
  /// 있으면 움직임 앞(0초 모습) > 움직임 구간(간격마다 한 장) > 움직임 뒤(끝 모습)
  static List<OverlayFrameSlot> _buildFullPathSlots({
    required ({Duration start, Duration end})? cameraSpan,
    required Duration totalDuration,
    required double videoFramesPerSecond,
    required TrajectoryOverrun overrun,
  }) {
    if (cameraSpan == null) {
      return <OverlayFrameSlot>[
        OverlayFrameSlot(
          startTime: Duration.zero,
          endTime: totalDuration,
          sampleTime: Duration.zero,
        ),
      ];
    }
    return <OverlayFrameSlot>[
      if (cameraSpan.start > Duration.zero)
        OverlayFrameSlot(
          startTime: Duration.zero,
          endTime: cameraSpan.start,
          sampleTime: Duration.zero,
        ),
      ..._buildMovingSlots(
        firstStartTime: cameraSpan.start,
        movingEndTime: cameraSpan.end,
        videoFramesPerSecond: videoFramesPerSecond,
        overrun: overrun,
      ),
      if (cameraSpan.end < totalDuration)
        OverlayFrameSlot(
          startTime: cameraSpan.end,
          endTime: totalDuration,
          sampleTime: cameraSpan.end,
        ),
    ];
  }

  /// 타구들의 카메라 움직임 표본 구간 합 (영상 길이 안으로 자름, 없으면 null)
  static ({Duration start, Duration end})? _cameraMotionSpan(
    List<BallFlight> flights,
    Duration totalDuration,
  ) {
    final List<CameraMotionTrack> tracks = <CameraMotionTrack>[
      for (final BallFlight flight in flights) ?flight.cameraMotion,
    ];
    if (tracks.isEmpty) return null;
    final Duration start = _earliest(
      tracks.map((CameraMotionTrack track) => track.samples.first.time),
    );
    final Duration end = _min(
      _latest(tracks.map((CameraMotionTrack track) => track.samples.last.time)),
      totalDuration,
    );
    return start < end ? (start: start, end: end) : null;
  }

  /// 움직임 구간 > 같은 간격 구간들 (간격 = 프레임 간격, 최대 장수를 넘으면 넓힘)
  static List<OverlayFrameSlot> _buildMovingSlots({
    required Duration firstStartTime,
    required Duration movingEndTime,
    required double videoFramesPerSecond,
    required TrajectoryOverrun overrun,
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
          // 구간 가운데 시각: 보이는 동안의 평균 모습 (영상 끝 뒤 구간은 그리기 시각으로 변환)
          sampleTime: overrun.toDrawTime(
            startTime + (endTime - startTime) ~/ 2,
          ),
        ),
      );
    }
    return slots;
  }

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  /// 착지 뒤 선이 변하는 시간: 페이드 아웃 지우기, 꼬리가 착지점으로 따라오는 시간, 착지 효과·흐름 중 긴 쪽
  static Duration _changeAfterLandingOf(
    Iterable<BallFlight> drawnFlights,
    TrajectoryStyle style,
    Duration fadeOutDuration,
  ) => _max(
    _max(
      style.isFadeOutEnabled ? fadeOutDuration : Duration.zero,
      _latest(
        drawnFlights.map(
          (BallFlight flight) => TrajectoryVisibleRange.tailCatchUpDuration(
            flight.curve,
            style.tail,
          ),
        ),
      ),
    ),
    _latest(
      drawnFlights.map(
        (BallFlight flight) => TrajectoryAccentTiming.changeAfterLandingOf(
          flight.curve,
          style,
          isLandingEnd: flight.isLandingEnd,
        ),
      ),
    ),
  );

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;

  static Duration _earliest(Iterable<Duration> times) => times.reduce(_min);

  static Duration _latest(Iterable<Duration> times) => times.reduce(_max);
}
