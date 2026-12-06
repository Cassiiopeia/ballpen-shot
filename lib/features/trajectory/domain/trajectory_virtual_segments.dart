import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 보이는 진행 구간 한 조각: 진행률 [start, end], 가상 구간 여부
typedef TrajectoryProgressSegment = ({
  double start,
  double end,
  bool isVirtual,
});

/// 가상 구간 (#177) > 그리기 조각과 착지 표시 판단 (편집 화면 그리기와 영상 저장이 같은 TrajectoryPainter로 씀)
abstract final class TrajectoryVirtualSegments {
  /// 보이는 진행 구간 [start, end] > 관측·가상 조각 (시간순, 가상 구간 없으면 관측 조각 하나)
  static List<TrajectoryProgressSegment> split({
    required TrajectoryCurve curve,
    required List<TrajectoryVirtualSpan> virtualSpans,
    required double start,
    required double end,
  }) {
    final List<TrajectoryProgressSegment> segments =
        <TrajectoryProgressSegment>[];
    double cursor = start;
    for (final TrajectoryVirtualSpan span in virtualSpans) {
      final double spanStart = math.max(cursor, curve.progressAt(span.start));
      final double spanEnd = math.min(end, curve.progressAt(span.end));
      if (spanEnd <= spanStart) continue;
      if (spanStart > cursor) {
        segments.add((start: cursor, end: spanStart, isVirtual: false));
      }
      segments.add((start: spanStart, end: spanEnd, isVirtual: true));
      cursor = spanEnd;
    }
    if (cursor < end || segments.isEmpty) {
      segments.add((start: cursor, end: end, isVirtual: false));
    }
    return segments;
  }

  /// 착지 표시 대상: 가상 구간 뒤에 관측 점이 이어진 궤적 (하강까지 이은 타구, 끝만 옅은 상승은 제외)
  static bool hasLandingMarker({
    required TrajectoryCurve curve,
    required List<TrajectoryVirtualSpan> virtualSpans,
  }) =>
      !curve.isEmpty &&
      virtualSpans.any(
        (TrajectoryVirtualSpan span) => span.end < curve.endTime,
      );

  /// 궤적 끝이 가상 구간 안 (뒤에 관측 점 없이 옅게 이은 끝)
  static bool isEndVirtual({
    required TrajectoryCurve curve,
    required List<TrajectoryVirtualSpan> virtualSpans,
  }) =>
      !curve.isEmpty &&
      virtualSpans.any(
        (TrajectoryVirtualSpan span) =>
            span.start < curve.endTime && span.end >= curve.endTime,
      );
}
