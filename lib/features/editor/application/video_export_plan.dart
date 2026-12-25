import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/overlay_slot_builder.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_change_span.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';
import 'package:ballpen_shot/features/editor/application/overlay_frame_slot.dart';

export 'package:ballpen_shot/features/editor/application/overlay_frame_slot.dart';

/// 내보내기 계획: 궤적·표식이 움직이는 구간만 일정 간격으로 나눈 겹침 그림 구간 목록 (OverlaySlotBuilder)
/// 구간 3종류: 움직임 구간(간격마다 한 장), 마지막 점 이후 유지 구간(페이드 아웃 꺼짐), 전체 경로 고정 구간
/// 카메라 움직임이 있는 타구는 그 표본 구간 동안 선이 장면을 따라 움직이므로 움직임 구간에 포함 (#135)
/// 영상 끝을 넘는 궤적은 마지막 프레임을 lastFrameHoldDuration만큼 늘려 붙인 구간까지 계획에 포함 (#84)
@immutable
class VideoExportPlan {
  const VideoExportPlan._(
    this.slots, {
    this.lastFrameHoldDuration = Duration.zero,
  });

  /// 겹침 그림 초당 장수 상한 (60fps 영상까지 프레임마다 한 장)
  static const double maximumOverlayFramesPerSecond = 60;

  /// 영상 끝을 넘어 착지하는 선: 착지 모습(고리)을 보여 주며 더 멈춰 있는 시간 (#532)
  static const Duration landingLookDuration = Duration(milliseconds: 700);

  /// 겹침 그림 최대 장수 (60fps 10초, 긴 구간은 여러 프레임에 한 장)
  static const int maximumOverlayFrameCount = 600;

  /// 겹침 그림 없음 (궤적을 입히지 않는 저장)
  static const VideoExportPlan empty = VideoExportPlan._(<OverlayFrameSlot>[]);

  final List<OverlayFrameSlot> slots;

  /// 영상 끝 뒤에 마지막 프레임을 늘려 붙일 시간 (출력 영상 시간, 없으면 0)
  final Duration lastFrameHoldDuration;

  bool get isEmpty => slots.isEmpty;

  /// 타구·스타일·표식·수치·스코어 표시 구간·영상 길이·배속 > 구간 목록 (그릴 궤적도 스코어 표시도 없으면 빈 계획)
  /// 배속이 느리면 구간의 보이는 시간만 출력 영상 시간으로 늘어남 (그림 시각은 원본 시각 그대로)
  factory VideoExportPlan.build({
    required List<BallFlight> flights,
    required TrajectoryStyle style,
    required bool isFullPathVisible,
    required Duration videoDuration,
    required double videoFramesPerSecond,
    required Duration fadeOutDuration,
    double playbackSpeedFactor = 1,
    List<ShotMarkerWindow> markerWindows = const <ShotMarkerWindow>[],
    List<ShotNumberWindow> numberWindows = const <ShotNumberWindow>[],
    OverlayFadeWindow? scorecardWindow,
    ShotTrimRange? trim,
  }) {
    final VideoExportPlan sourcePlan = VideoExportPlan._build(
      flights: flights,
      style: style,
      isFullPathVisible: isFullPathVisible,
      videoDuration: videoDuration,
      videoFramesPerSecond: videoFramesPerSecond,
      fadeOutDuration: fadeOutDuration,
      markerWindows: markerWindows,
      numberWindows: numberWindows,
      scorecardWindow: scorecardWindow,
    ).trimmedTo(trim, videoDuration: videoDuration);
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

  /// 자른 구간 밖 구간을 버리고 경계로 자른 뒤 구간 시작을 0으로 당김 (그림 시각은 원본 시각 그대로)
  /// 구간 끝이 영상 끝보다 앞이면 영상 끝 뒤 늘임은 없음
  VideoExportPlan trimmedTo(
    ShotTrimRange? trim, {
    required Duration videoDuration,
  }) {
    if (trim == null) return this;
    final bool isEndTrimmed = trim.end < videoDuration;
    final Duration limit = isEndTrimmed
        ? trim.end
        : videoDuration + lastFrameHoldDuration;
    final List<OverlayFrameSlot> keptSlots = <OverlayFrameSlot>[];
    for (final OverlayFrameSlot slot in slots) {
      final Duration start = _max(slot.startTime, trim.start);
      final Duration end = _min(slot.endTime, limit);
      if (end <= start) continue;
      keptSlots.add(
        OverlayFrameSlot(
          startTime: start - trim.start,
          endTime: end - trim.start,
          sampleTime: slot.sampleTime,
        ),
      );
    }
    return VideoExportPlan._(
      keptSlots,
      lastFrameHoldDuration: isEndTrimmed
          ? Duration.zero
          : lastFrameHoldDuration,
    );
  }

  factory VideoExportPlan._build({
    required List<BallFlight> flights,
    required TrajectoryStyle style,
    required bool isFullPathVisible,
    required Duration videoDuration,
    required double videoFramesPerSecond,
    required Duration fadeOutDuration,
    required List<ShotMarkerWindow> markerWindows,
    required List<ShotNumberWindow> numberWindows,
    required OverlayFadeWindow? scorecardWindow,
  }) {
    final List<BallFlight> drawnFlights = <BallFlight>[
      for (final BallFlight flight in flights)
        if (flight.points.isNotEmpty) flight,
    ];
    if ((drawnFlights.isEmpty && scorecardWindow == null) ||
        videoDuration <= Duration.zero) {
      return const VideoExportPlan._(<OverlayFrameSlot>[]);
    }
    // 영상 끝 뒤 남은 궤적: 마지막 프레임에 멈춘 채 마저 그림
    final TrajectoryOverrun overrun = TrajectoryOverrun.ofShot(
      flights: drawnFlights,
      videoDuration: videoDuration,
      style: style,
      isFullPathVisible: isFullPathVisible,
    );
    // 유지 시간 = 남은 궤적 + 착지 모습 (끝에서 바로 끊기면 착지가 한 번도 안 보임), 지우기가 더 길면 지우기 끝까지
    final Duration landingLookEnd = overrun.remainingDuration > Duration.zero
        ? overrun.landingHoldDuration + landingLookDuration
        : Duration.zero;
    final Duration holdDuration = overrun.holdDuration > landingLookEnd
        ? overrun.holdDuration
        : landingLookEnd;
    final Duration totalDuration = videoDuration + holdDuration;
    final ({Duration start, Duration end})? cameraSpan = _cameraMotionSpan(
      drawnFlights,
      totalDuration,
    );
    final List<OverlayFrameSlot> slots = OverlaySlotBuilder.build(
      spans: <OverlayChangeSpan>[
        if (drawnFlights.isEmpty)
          ...const <OverlayChangeSpan>[]
        else if (isFullPathVisible)
          ..._fullPathSpans(
            cameraSpan: cameraSpan,
            totalDuration: totalDuration,
          )
        else
          ..._lineSpans(
            drawnFlights: drawnFlights,
            style: style,
            videoDuration: videoDuration,
            totalDuration: totalDuration,
            fadeOutDuration: fadeOutDuration,
            cameraSpan: cameraSpan,
          ),
        // 표식 보이는 구간 (장면을 따르는 표본 구간·페이드는 움직임, 나머지는 한 장)
        for (final ShotMarkerWindow window in markerWindows)
          ...window.toChangeSpans(totalDuration),
        // 수치 보이는 구간 (올라가는 동안 움직임)
        for (final ShotNumberWindow window in numberWindows)
          ...window.toChangeSpans(
            videoDuration: videoDuration,
            totalDuration: totalDuration,
          ),
        // 스코어 표시 보이는 구간 (페이드만 움직임)
        ...?scorecardWindow?.toChangeSpans(totalDuration),
      ],
      totalDuration: totalDuration,
      videoFramesPerSecond: videoFramesPerSecond,
      overrun: overrun,
    );
    if (slots.isEmpty) return const VideoExportPlan._(<OverlayFrameSlot>[]);
    return VideoExportPlan._(slots, lastFrameHoldDuration: holdDuration);
  }

  /// 선이 그려지는 구간: 첫 타구 시작 > 착지 뒤 변화 끝까지 움직임, 끝 모습이 남으면 영상 끝까지 그 모습
  static List<OverlayChangeSpan> _lineSpans({
    required List<BallFlight> drawnFlights,
    required TrajectoryStyle style,
    required Duration videoDuration,
    required Duration totalDuration,
    required Duration fadeOutDuration,
    required ({Duration start, Duration end})? cameraSpan,
  }) {
    final Duration firstStartTime = _earliest(
      drawnFlights.map((BallFlight flight) => flight.curve.startTime),
    );
    final Duration lastEndTime = _latest(
      drawnFlights.map((BallFlight flight) => flight.curve.endTime),
    );
    if (firstStartTime >= videoDuration) return const <OverlayChangeSpan>[];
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
    return <OverlayChangeSpan>[
      (start: firstStartTime, end: movingEndTime, isMoving: true),
      if (isLastLookKept)
        (start: movingEndTime, end: totalDuration, isMoving: false),
    ];
  }

  /// 전체 경로 고정: 카메라 움직임이 없으면 같은 모습 한 구간
  /// 있으면 움직임 앞(0초 모습) > 움직임 구간 > 움직임 뒤(끝 모습)
  static List<OverlayChangeSpan> _fullPathSpans({
    required ({Duration start, Duration end})? cameraSpan,
    required Duration totalDuration,
  }) {
    if (cameraSpan == null) {
      return <OverlayChangeSpan>[
        (start: Duration.zero, end: totalDuration, isMoving: false),
      ];
    }
    return <OverlayChangeSpan>[
      (start: Duration.zero, end: cameraSpan.start, isMoving: false),
      (start: cameraSpan.start, end: cameraSpan.end, isMoving: true),
      (start: cameraSpan.end, end: totalDuration, isMoving: false),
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

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  /// 착지 뒤 선이 변하는 시간: 페이드 아웃 지우기, 꼬리가 착지점으로 따라오는 시간, 착지 효과·흐름 중 긴 쪽
  static Duration _changeAfterLandingOf(
    Iterable<BallFlight> drawnFlights,
    TrajectoryStyle style,
    Duration fadeOutDuration,
  ) => _max(
    _max(
      _max(
        style.isFadeOutEnabled ? fadeOutDuration : Duration.zero,
        // 착지 뒤 튐
        _latest(drawnFlights.map((BallFlight flight) => flight.bounceDuration)),
      ),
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
