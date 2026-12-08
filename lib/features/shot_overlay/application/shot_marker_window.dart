import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/shot_overlay/application/overlay_change_span.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';

/// 타구 하나의 표식(타석·타깃)이 보이는 구간: 시작·끝 0.25초 페이드, null 끝은 영상 처음·끝까지
/// 카메라 움직임이 있는 타구는 표본 구간 안에서만 (밖은 보정 값이 끝 값에 멈춰 표식이 화면에 붙음)
@immutable
class ShotMarkerWindow {
  const ShotMarkerWindow({
    required this.flightIndex,
    required this.start,
    required this.end,
    required this.isSceneFollowing,
  });

  // 보이기·숨기기 페이드 시간
  static const Duration fadeDuration = Duration(milliseconds: 250);

  /// 타구 목록에서의 번호
  final int flightIndex;

  /// 보이기 시작 (null = 영상 처음부터, 페이드 없음)
  final Duration? start;

  /// 숨기 끝 (null = 영상 끝·끝 프레임 유지까지, 페이드 없음)
  final Duration? end;

  /// 카메라 움직임을 따라 프레임마다 자리가 바뀜
  final bool isSceneFollowing;

  /// 시각 > 불투명도 (0 숨김, 1 보임, 시작·끝 페이드 구간은 그 사이)
  double opacityAt(Duration time) {
    final Duration? start = this.start;
    final Duration? end = this.end;
    if ((start != null && time < start) || (end != null && time > end)) {
      return 0;
    }
    double opacity = 1;
    if (start != null) opacity = _fadeProgress(time - start);
    if (end != null && _fadeProgress(end - time) < opacity) {
      opacity = _fadeProgress(end - time);
    }
    return opacity;
  }

  /// 시각에 표식이 보이는지
  bool isVisibleAt(Duration time) => opacityAt(time) > 0;

  /// 영상 저장 구간: 장면을 따르면 전체가 움직임, 아니면 페이드만 움직임 + 가운데 한 장
  List<OverlayChangeSpan> toChangeSpans(Duration totalDuration) {
    final Duration visibleStart = start ?? Duration.zero;
    final Duration visibleEnd = end ?? totalDuration;
    if (visibleEnd <= visibleStart) return const <OverlayChangeSpan>[];
    if (isSceneFollowing) {
      return <OverlayChangeSpan>[
        (start: visibleStart, end: visibleEnd, isMoving: true),
      ];
    }
    final Duration staticStart = start == null
        ? visibleStart
        : _min(visibleStart + fadeDuration, visibleEnd);
    final Duration staticEnd = end == null
        ? visibleEnd
        : _max(visibleEnd - fadeDuration, staticStart);
    return <OverlayChangeSpan>[
      if (staticStart > visibleStart)
        (start: visibleStart, end: staticStart, isMoving: true),
      if (staticEnd > staticStart)
        (start: staticStart, end: staticEnd, isMoving: false),
      if (visibleEnd > staticEnd)
        (start: staticEnd, end: visibleEnd, isMoving: true),
    ];
  }

  static double _fadeProgress(Duration elapsed) =>
      (elapsed.inMicroseconds / fadeDuration.inMicroseconds).clamp(0.0, 1.0);

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;

  /// 타구별 보이는 구간: 점 있는 타구를 표시 시각순으로 나눠 차례(앞 타구 시각 > 다음 타구 시각)를 줌
  /// 차례를 자르는 2가지: 카메라 움직임 표본 구간, 숨김 시각(장면 컷). 첫 차례는 영상 처음, 마지막 차례는 끝까지
  static List<ShotMarkerWindow> windowsOf(List<BallFlight> flights) {
    final List<int> orderedIndexes =
        <int>[
          for (final (int flightIndex, BallFlight flight) in flights.indexed)
            if (flight.points.isNotEmpty) flightIndex,
        ]..sort(
          (int first, int second) => flights[first].markerTime!.compareTo(
            flights[second].markerTime!,
          ),
        );
    final List<ShotMarkerWindow> windows = <ShotMarkerWindow>[];
    for (final (int order, int flightIndex) in orderedIndexes.indexed) {
      final BallFlight flight = flights[flightIndex];
      Duration? start = order == 0 ? null : flight.markerTime;
      Duration? end = order == orderedIndexes.length - 1
          ? null
          : flights[orderedIndexes[order + 1]].markerTime;
      // 카메라 표본 구간 안으로
      final CameraMotionTrack? motion = flight.cameraMotion;
      if (motion != null) {
        start = _latestOf(start, motion.samples.first.time);
        end = _earliestOf(end, motion.samples.last.time);
      }
      end = _earliestOf(end, flight.visibleUntil);
      // 영상 처음부터면 페이드 없이 바로 보임
      if (start == Duration.zero) start = null;
      if (start != null && end != null && end <= start) continue;
      windows.add(
        ShotMarkerWindow(
          flightIndex: flightIndex,
          start: start,
          end: end,
          isSceneFollowing: motion != null,
        ),
      );
    }
    return windows;
  }

  /// 둘 중 늦은 시각 (null = 제한 없음)
  static Duration? _latestOf(Duration? first, Duration? second) {
    if (first == null) return second;
    if (second == null) return first;
    return _max(first, second);
  }

  /// 둘 중 이른 시각 (null = 제한 없음)
  static Duration? _earliestOf(Duration? first, Duration? second) {
    if (first == null) return second;
    if (second == null) return first;
    return _min(first, second);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotMarkerWindow &&
          other.flightIndex == flightIndex &&
          other.start == start &&
          other.end == end &&
          other.isSceneFollowing == isSceneFollowing;

  @override
  int get hashCode => Object.hash(flightIndex, start, end, isSceneFollowing);
}
