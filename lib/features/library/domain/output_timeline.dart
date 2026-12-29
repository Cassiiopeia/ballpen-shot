import 'dart:math' as math;

import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 원본 영상의 한 구간과 그 구간의 배속
typedef SpeedSegment = ({Duration start, Duration end, double speed});

/// 원본 시각 <-> 저장 영상 시각: 자른 구간 + 전체 배속 + 치는 순간 느린 구간
/// 겹침 계획, 저장 길이, 엔진 구간, 미리보기 속도, 필름 칸 폭이 함께 읽음
class OutputTimeline {
  OutputTimeline._(this.segments);

  // 치는 순간 앞뒤로 느리게 하는 길이
  static const Duration leadBeforeImpact = Duration(milliseconds: 250);
  static const Duration tailAfterImpact = Duration(milliseconds: 600);

  /// 남는 구간을 시간 순서로 빈틈없이 덮음
  final List<SpeedSegment> segments;

  /// slowFactor 1 이면 느린 구간 없음, 전체 배속과 겹치면 더 느린 쪽
  factory OutputTimeline.of({
    required Duration videoDuration,
    ShotTrimRange? trim,
    double baseSpeed = 1,
    double slowFactor = 1,
    List<BallFlight> flights = const <BallFlight>[],
  }) {
    final Duration keptStart = trim?.start ?? Duration.zero;
    final Duration keptEnd = trim == null || trim.end > videoDuration
        ? videoDuration
        : trim.end;
    final double slowSpeed = math.min(baseSpeed, slowFactor);
    final List<SpeedSegment> segments = <SpeedSegment>[];
    Duration cursor = keptStart;
    if (slowSpeed < baseSpeed) {
      for (final (Duration start, Duration end) in slowWindowsOf(flights)) {
        final Duration from = start < cursor ? cursor : start;
        final Duration to = end > keptEnd ? keptEnd : end;
        if (to <= from) continue;
        if (from > cursor) {
          segments.add((start: cursor, end: from, speed: baseSpeed));
        }
        segments.add((start: from, end: to, speed: slowSpeed));
        cursor = to;
      }
    }
    if (keptEnd > cursor || segments.isEmpty) {
      segments.add((start: cursor, end: keptEnd, speed: baseSpeed));
    }
    return OutputTimeline._(segments);
  }

  /// 타구의 치는 순간 앞뒤 구간 (시간 순, 겹치면 합침)
  static List<(Duration, Duration)> slowWindowsOf(List<BallFlight> flights) {
    final List<Duration> impacts = <Duration>[
      for (final BallFlight flight in flights)
        if (flight.impactTime ?? flight.points.firstOrNull?.time
            case final Duration impact)
          impact,
    ]..sort();
    final List<(Duration, Duration)> windows = <(Duration, Duration)>[];
    for (final Duration impact in impacts) {
      final Duration start = impact - leadBeforeImpact;
      final Duration end = impact + tailAfterImpact;
      if (windows.isNotEmpty && start <= windows.last.$2) {
        windows.last = (windows.last.$1, end);
      } else {
        windows.add((start < Duration.zero ? Duration.zero : start, end));
      }
    }
    return windows;
  }

  /// 원본 시각 > 저장 영상 시각 (남는 구간 밖은 경계로)
  Duration toOutput(Duration sourceTime) {
    double microseconds = 0;
    for (final SpeedSegment segment in segments) {
      if (sourceTime <= segment.start) break;
      final Duration end = sourceTime < segment.end ? sourceTime : segment.end;
      microseconds += (end - segment.start).inMicroseconds / segment.speed;
    }
    return Duration(microseconds: microseconds.round());
  }

  /// 저장 영상 시각 > 원본 시각 (남는 구간 밖은 경계로)
  Duration toSource(Duration outputTime) {
    double remaining = outputTime.inMicroseconds.toDouble();
    if (remaining <= 0) return segments.first.start;
    for (final SpeedSegment segment in segments) {
      final double length =
          (segment.end - segment.start).inMicroseconds / segment.speed;
      if (remaining <= length) {
        return segment.start +
            Duration(microseconds: (remaining * segment.speed).round());
      }
      remaining -= length;
    }
    return segments.last.end;
  }

  Duration get outputDuration => toOutput(segments.last.end);
}
