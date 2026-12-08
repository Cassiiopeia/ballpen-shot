import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_change_span.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';

/// 보이는 구간 목록 > 겹침 그림 구간: 움직임 구간은 간격마다 한 장, 나머지 보이는 구간은 경계마다 한 장
/// 움직임 구간이 겹치면 합침, 간격 = 프레임 간격 (움직임 구간 합이 최대 장수를 넘으면 넓힘)
abstract final class OverlaySlotBuilder {
  static List<OverlayFrameSlot> build({
    required List<OverlayChangeSpan> spans,
    required Duration totalDuration,
    required double videoFramesPerSecond,
    required TrajectoryOverrun overrun,
  }) {
    final List<OverlayChangeSpan> visibleSpans = <OverlayChangeSpan>[
      for (final OverlayChangeSpan span in spans)
        if (_min(span.end, totalDuration) > _max(span.start, Duration.zero))
          (
            start: _max(span.start, Duration.zero),
            end: _min(span.end, totalDuration),
            isMoving: span.isMoving,
          ),
    ];
    final List<OverlayChangeSpan> movingSpans = _mergeMovingSpans(visibleSpans);
    final List<OverlayFrameSlot> slots =
        <OverlayFrameSlot>[
          ..._buildStaticSlots(visibleSpans, movingSpans, overrun),
          ..._buildMovingSlots(movingSpans, videoFramesPerSecond, overrun),
        ]..sort(
          (OverlayFrameSlot first, OverlayFrameSlot second) =>
              first.startTime.compareTo(second.startTime),
        );
    return slots;
  }

  /// 움직임 구간만 시간순으로 합침 (겹치거나 맞닿으면 하나)
  static List<OverlayChangeSpan> _mergeMovingSpans(
    List<OverlayChangeSpan> spans,
  ) {
    final List<OverlayChangeSpan> sortedSpans =
        <OverlayChangeSpan>[
          for (final OverlayChangeSpan span in spans)
            if (span.isMoving) span,
        ]..sort(
          (OverlayChangeSpan first, OverlayChangeSpan second) =>
              first.start.compareTo(second.start),
        );
    final List<OverlayChangeSpan> mergedSpans = <OverlayChangeSpan>[];
    for (final OverlayChangeSpan span in sortedSpans) {
      if (mergedSpans.isNotEmpty && span.start <= mergedSpans.last.end) {
        final OverlayChangeSpan previous = mergedSpans.removeLast();
        mergedSpans.add((
          start: previous.start,
          end: _max(previous.end, span.end),
          isMoving: true,
        ));
      } else {
        mergedSpans.add(span);
      }
    }
    return mergedSpans;
  }

  /// 움직이지 않는 보이는 조각: 모든 구간 경계로 나눈 조각 중 움직임 밖이고 보이는 것마다 한 장 (그 조각 시작 시각 모습)
  static List<OverlayFrameSlot> _buildStaticSlots(
    List<OverlayChangeSpan> visibleSpans,
    List<OverlayChangeSpan> movingSpans,
    TrajectoryOverrun overrun,
  ) {
    final List<Duration> boundaries = <Duration>{
      for (final OverlayChangeSpan span in visibleSpans) ...<Duration>[
        span.start,
        span.end,
      ],
    }.toList()..sort();
    final List<OverlayFrameSlot> slots = <OverlayFrameSlot>[];
    for (
      int boundaryIndex = 1;
      boundaryIndex < boundaries.length;
      boundaryIndex++
    ) {
      final Duration pieceStart = boundaries[boundaryIndex - 1];
      final Duration pieceEnd = boundaries[boundaryIndex];
      final bool isMovingPiece = movingSpans.any(
        (OverlayChangeSpan span) =>
            span.start <= pieceStart && pieceEnd <= span.end,
      );
      final bool isVisiblePiece = visibleSpans.any(
        (OverlayChangeSpan span) =>
            span.start <= pieceStart && pieceEnd <= span.end,
      );
      if (isMovingPiece || !isVisiblePiece) continue;
      slots.add(
        OverlayFrameSlot(
          startTime: pieceStart,
          endTime: pieceEnd,
          sampleTime: overrun.toDrawTime(pieceStart),
        ),
      );
    }
    return slots;
  }

  /// 움직임 구간 > 같은 간격 구간들 (간격 = 프레임 간격, 움직임 합이 최대 장수를 넘으면 넓힘)
  static List<OverlayFrameSlot> _buildMovingSlots(
    List<OverlayChangeSpan> movingSpans,
    double videoFramesPerSecond,
    TrajectoryOverrun overrun,
  ) {
    final int totalMovingMicroseconds = movingSpans.fold(
      0,
      (int total, OverlayChangeSpan span) =>
          total + (span.end - span.start).inMicroseconds,
    );
    if (totalMovingMicroseconds <= 0) return const <OverlayFrameSlot>[];
    final double overlayFramesPerSecond =
        videoFramesPerSecond > 0 &&
            videoFramesPerSecond < VideoExportPlan.maximumOverlayFramesPerSecond
        ? videoFramesPerSecond
        : VideoExportPlan.maximumOverlayFramesPerSecond;
    final Duration interval = _max(
      Duration(
        microseconds: (Duration.microsecondsPerSecond / overlayFramesPerSecond)
            .round(),
      ),
      Duration(
        microseconds:
            (totalMovingMicroseconds / VideoExportPlan.maximumOverlayFrameCount)
                .ceil(),
      ),
    );
    return <OverlayFrameSlot>[
      for (final OverlayChangeSpan span in movingSpans)
        for (
          Duration startTime = span.start;
          startTime < span.end;
          startTime += interval
        )
          OverlayFrameSlot(
            startTime: startTime,
            endTime: _min(startTime + interval, span.end),
            // 구간 가운데 시각: 보이는 동안의 평균 모습 (영상 끝 뒤 구간은 그리기 시각으로 변환)
            sampleTime: overrun.toDrawTime(
              startTime +
                  (_min(startTime + interval, span.end) - startTime) ~/ 2,
            ),
          ),
    ];
  }

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;
}
