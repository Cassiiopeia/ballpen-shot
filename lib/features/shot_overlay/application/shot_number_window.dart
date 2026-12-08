import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/shot_overlay/application/overlay_change_span.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 타구 하나의 수치(비거리·비행 시간)가 보이는 구간: 출발(임팩트, 없으면 첫 점) > 착지까지 올라감 > 표식 구간 끝까지 유지
/// 동작 줄이기면 올라가기·페이드 없이 최종 값
@immutable
class ShotNumberWindow {
  const ShotNumberWindow({
    required this.visibility,
    required this.countStart,
    required this.countEnd,
    required this.flightTime,
    required this.isCountingEnabled,
  });

  /// 보이는 구간·페이드 (표식과 같은 규칙, 시작만 출발 시각)
  final ShotMarkerWindow visibility;

  /// 올라가기 시작 (출발) · 끝 (선 끝)
  final Duration countStart;
  final Duration countEnd;

  /// 보여 줄 비행 시간 (끄거나 착지 전에 잘린 선이면 null)
  final Duration? flightTime;

  final bool isCountingEnabled;

  int get flightIndex => visibility.flightIndex;

  /// 시각 > 불투명도 (0 숨김)
  double opacityAt(Duration time) {
    final double opacity = visibility.opacityAt(time);
    if (isCountingEnabled) return opacity;
    // 페이드 없이: 출발 시각부터 바로 보임
    final Duration? start = visibility.start;
    final Duration? end = visibility.end;
    final bool isInside =
        (start == null || time >= start) && (end == null || time <= end);
    return isInside ? 1 : 0;
  }

  /// 시각 > 올라간 비율 (0..1)
  double progressAt(Duration time) {
    if (!isCountingEnabled) return 1;
    return ((time - countStart).inMicroseconds /
            (countEnd - countStart).inMicroseconds)
        .clamp(0.0, 1.0);
  }

  /// 최종 값이 보이지 않는 시각이면 보이는 시각, 이미 보이면 null
  Duration? revealTimeFor(Duration time) {
    if (time >= countEnd && visibility.opacityAt(time) >= 1) return null;
    final Duration revealTime = countEnd + ShotMarkerWindow.fadeDuration;
    final Duration? end = visibility.end;
    if (end == null) return revealTime;
    final Duration latest = end - ShotMarkerWindow.fadeDuration;
    return revealTime < latest ? revealTime : latest;
  }

  /// 영상 저장 구간: 보이는 구간·페이드 + 올라가는 동안 움직임
  /// 착지가 영상 끝 뒤면 마지막 프레임 유지 구간 끝(totalDuration)까지 올라감
  List<OverlayChangeSpan> toChangeSpans({
    required Duration videoDuration,
    required Duration totalDuration,
  }) {
    final Duration playbackCountEnd = countEnd > videoDuration
        ? totalDuration
        : countEnd;
    return <OverlayChangeSpan>[
      ...visibility.toChangeSpans(totalDuration),
      if (isCountingEnabled && playbackCountEnd > countStart)
        (start: countStart, end: playbackCountEnd, isMoving: true),
    ];
  }

  /// 타구별 수치 구간: 점 2개 이상이고 보여 줄 값(비거리 입력, 켠 비행 시간)이 있는 타구만
  /// 착지 전에 잘린 선은 비행 시간을 알 수 없어 비거리만
  static List<ShotNumberWindow> windowsOf(
    List<BallFlight> flights,
    ShotNumberSettings numbers, {
    bool isCountingEnabled = true,
  }) {
    final List<ShotNumberWindow> windows = <ShotNumberWindow>[];
    for (final ShotMarkerWindow marker in ShotMarkerWindow.windowsOf(flights)) {
      final BallFlight flight = flights[marker.flightIndex];
      if (flight.landingIndex == null) continue;
      final Duration countStart = flight.markerTime!;
      final Duration countEnd = flight.points.last.time;
      if (countEnd <= countStart) continue;
      final Duration? flightTime =
          numbers.isFlightTimeVisible && flight.isLandingEnd
          ? countEnd - countStart
          : null;
      if (flight.carryDistance == null && flightTime == null) continue;
      // 표식 구간이 출발보다 늦게 열리면 그때부터
      final Duration? markerStart = marker.start;
      final Duration start = markerStart != null && markerStart > countStart
          ? markerStart
          : countStart;
      final Duration? end = marker.end;
      if (end != null && end <= start) continue;
      windows.add(
        ShotNumberWindow(
          visibility: ShotMarkerWindow(
            flightIndex: marker.flightIndex,
            start: start == Duration.zero ? null : start,
            end: end,
            isSceneFollowing: marker.isSceneFollowing,
          ),
          countStart: countStart,
          countEnd: countEnd,
          flightTime: flightTime,
          isCountingEnabled: isCountingEnabled,
        ),
      );
    }
    return windows;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotNumberWindow &&
          other.visibility == visibility &&
          other.countStart == countStart &&
          other.countEnd == countEnd &&
          other.flightTime == flightTime &&
          other.isCountingEnabled == isCountingEnabled;

  @override
  int get hashCode => Object.hash(
    visibility,
    countStart,
    countEnd,
    flightTime,
    isCountingEnabled,
  );
}
