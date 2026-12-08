import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/shot_overlay/application/overlay_change_span.dart';

/// 영상 위 요소가 보이는 구간 (표식·수치·스코어 표시 공용): 시작·끝 0.25초 페이드, null 끝은 영상 처음·끝까지
@immutable
class OverlayFadeWindow {
  const OverlayFadeWindow({
    this.start,
    this.end,
    this.isSceneFollowing = false,
    this.isFadeEnabled = true,
  });

  // 보이기·숨기기 페이드 시간
  static const Duration fadeDuration = Duration(milliseconds: 250);

  /// 보이기 시작 (null = 영상 처음부터, 페이드 없음)
  final Duration? start;

  /// 숨기 끝 (null = 영상 끝·끝 프레임 유지까지, 페이드 없음)
  final Duration? end;

  /// 카메라 움직임을 따라 프레임마다 자리가 바뀜
  final bool isSceneFollowing;

  /// 동작 줄이기면 false (구간 안에서 바로 보임)
  final bool isFadeEnabled;

  /// 시각 > 불투명도 (0 숨김, 1 보임, 시작·끝 페이드 구간은 그 사이)
  double opacityAt(Duration time) {
    final Duration? start = this.start;
    final Duration? end = this.end;
    if ((start != null && time < start) || (end != null && time > end)) {
      return 0;
    }
    if (!isFadeEnabled) return 1;
    double opacity = 1;
    if (start != null) opacity = _fadeProgress(time - start);
    if (end != null && _fadeProgress(end - time) < opacity) {
      opacity = _fadeProgress(end - time);
    }
    return opacity;
  }

  /// 시각에 보이는지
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
    final Duration staticStart = start == null || !isFadeEnabled
        ? visibleStart
        : _min(visibleStart + fadeDuration, visibleEnd);
    final Duration staticEnd = end == null || !isFadeEnabled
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OverlayFadeWindow &&
          other.runtimeType == runtimeType &&
          other.start == start &&
          other.end == end &&
          other.isSceneFollowing == isSceneFollowing &&
          other.isFadeEnabled == isFadeEnabled;

  @override
  int get hashCode => Object.hash(start, end, isSceneFollowing, isFadeEnabled);
}
