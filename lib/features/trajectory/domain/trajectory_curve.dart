import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 궤적 곡선: 찍은 점 > centripetal Catmull-Rom 표본, 영상 시각 > 진행률
/// 점 i는 표본 `i * samplesPerSpan`에 위치, 진행률은 표본 인덱스 비율(0..1)
@immutable
class TrajectoryCurve {
  const TrajectoryCurve._(this._points, this.samples);

  /// 찍은 점(시간순) > 곡선. 0개 empty, 1개 표본 1개, 2개 직선
  factory TrajectoryCurve.fromPoints(List<TrajectoryPoint> points) {
    if (points.isEmpty) {
      return empty;
    }
    final fixedPoints = List<TrajectoryPoint>.unmodifiable(points);
    return TrajectoryCurve._(
      fixedPoints,
      List<Offset>.unmodifiable(_buildSamples(fixedPoints)),
    );
  }

  static const TrajectoryCurve empty = TrajectoryCurve._(
    <TrajectoryPoint>[],
    <Offset>[],
  );

  // 찍은 점 사이 한 구간을 나누는 칸 수
  static const int samplesPerSpan = 24;

  // centripetal Catmull-Rom 매듭 간격 지수
  static const double _centripetalAlpha = 0.5;

  // 같은 위치로 보는 거리 (정규화 좌표)
  static const double _samePositionDistance = 1e-9;

  // 머리 속도를 재는 직전 시간 (50ms)
  static const Duration velocitySampleWindow = Duration(milliseconds: 50);

  final List<TrajectoryPoint> _points;

  // 정규화 좌표 표본 (찍은 점을 정확히 지남)
  final List<Offset> samples;

  bool get isEmpty => _points.isEmpty;

  Duration get startTime => isEmpty ? Duration.zero : _points.first.time;

  Duration get endTime => isEmpty ? Duration.zero : _points.last.time;

  /// 영상 시각 > 진행률(0..1). 시작 전 0, 끝 이후 1, 점 사이는 시간 선형 보간
  double progressAt(Duration time) {
    if (isEmpty || time < startTime) {
      return 0;
    }
    if (time >= endTime) {
      return 1;
    }
    final spanIndex = _findSpanIndexAt(time);
    final spanStartTime = _points[spanIndex].time;
    final spanEndTime = _points[spanIndex + 1].time;
    final spanFraction =
        (time - spanStartTime).inMicroseconds /
        (spanEndTime - spanStartTime).inMicroseconds;
    return (spanIndex + spanFraction) / (_points.length - 1);
  }

  /// 영상 시각 > 머리 위치. 점이 없거나 시작 전이면 null
  Offset? positionAt(Duration time) {
    if (isEmpty || time < startTime) {
      return null;
    }
    return _positionAtSampleIndex(progressAt(time) * (samples.length - 1));
  }

  /// 영상 시각 > 머리 속도(정규화 좌표/초): 직전 window 동안의 변위 / window
  /// 시작 전 0, 시작 직후는 출발점부터의 변위만 반영, 끝난 뒤 window가 지나면 0
  Offset headVelocityAt(
    Duration time, {
    Duration window = velocitySampleWindow,
  }) {
    final headPosition = positionAt(time);
    if (headPosition == null || window <= Duration.zero) {
      return Offset.zero;
    }
    final earlierTime = time - window;
    final earlierPosition = positionAt(
      earlierTime < startTime ? startTime : earlierTime,
    )!;
    final windowSeconds =
        window.inMicroseconds / Duration.microsecondsPerSecond;
    return (headPosition - earlierPosition) / windowSeconds;
  }

  /// 진행 구간 > 표본 목록 (양 끝은 보간한 정확한 위치)
  List<Offset> samplesBetween(double startProgress, double endProgress) {
    if (isEmpty) {
      return const <Offset>[];
    }
    final clampedStartProgress = startProgress.clamp(0.0, 1.0);
    final clampedEndProgress = endProgress.clamp(0.0, 1.0);
    if (clampedEndProgress < clampedStartProgress) {
      return const <Offset>[];
    }
    final lastSampleIndex = samples.length - 1;
    final startSampleIndex = clampedStartProgress * lastSampleIndex;
    final endSampleIndex = clampedEndProgress * lastSampleIndex;

    final visibleSamples = <Offset>[_positionAtSampleIndex(startSampleIndex)];
    for (
      var sampleIndex = startSampleIndex.floor() + 1;
      sampleIndex < endSampleIndex;
      sampleIndex++
    ) {
      visibleSamples.add(samples[sampleIndex]);
    }
    if (endSampleIndex > startSampleIndex) {
      visibleSamples.add(_positionAtSampleIndex(endSampleIndex));
    }
    return visibleSamples;
  }

  /// 시각이 속한 구간의 시작 점 인덱스 (startTime <= time < endTime 전제)
  int _findSpanIndexAt(Duration time) {
    for (var pointIndex = _points.length - 2; pointIndex > 0; pointIndex--) {
      if (_points[pointIndex].time <= time) {
        return pointIndex;
      }
    }
    return 0;
  }

  /// 소수 표본 인덱스 > 이웃 표본 사이 선형 보간 위치
  Offset _positionAtSampleIndex(double sampleIndex) {
    final lastSampleIndex = samples.length - 1;
    final lowerSampleIndex = sampleIndex.floor().clamp(0, lastSampleIndex);
    final upperSampleIndex = math.min(lowerSampleIndex + 1, lastSampleIndex);
    final fraction = sampleIndex - lowerSampleIndex;
    if (fraction <= 0 || upperSampleIndex == lowerSampleIndex) {
      return samples[lowerSampleIndex];
    }
    return Offset.lerp(
      samples[lowerSampleIndex],
      samples[upperSampleIndex],
      fraction,
    )!;
  }

  /// 찍은 점 > 표본 목록 (구간 끝은 찍은 점 좌표 그대로)
  static List<Offset> _buildSamples(List<TrajectoryPoint> points) {
    final samples = <Offset>[points.first.position];
    for (var spanIndex = 0; spanIndex < points.length - 1; spanIndex++) {
      final spanStart = points[spanIndex].position;
      final spanEnd = points[spanIndex + 1].position;
      final controlBefore = _resolveOuterControl(
        neighbor: spanIndex > 0 ? points[spanIndex - 1].position : null,
        near: spanStart,
        far: spanEnd,
      );
      final controlAfter = _resolveOuterControl(
        neighbor: spanIndex + 2 < points.length
            ? points[spanIndex + 2].position
            : null,
        near: spanEnd,
        far: spanStart,
      );
      for (var step = 1; step < samplesPerSpan; step++) {
        samples.add(
          _interpolateSpan(
            controlBefore,
            spanStart,
            spanEnd,
            controlAfter,
            step / samplesPerSpan,
          ),
        );
      }
      samples.add(spanEnd);
    }
    return samples;
  }

  /// 구간 바깥 제어점: 이웃 점이 없거나 같은 위치면 구간을 뒤집어 만든 점
  static Offset _resolveOuterControl({
    required Offset? neighbor,
    required Offset near,
    required Offset far,
  }) {
    if (neighbor == null ||
        (neighbor - near).distance < _samePositionDistance) {
      return near * 2 - far;
    }
    return neighbor;
  }

  /// centripetal Catmull-Rom (Barry-Goldman): 구간 안 비율(0..1) > 위치
  static Offset _interpolateSpan(
    Offset controlBefore,
    Offset spanStart,
    Offset spanEnd,
    Offset controlAfter,
    double spanFraction,
  ) {
    // 길이 0 구간은 매듭 간격이 0이라 나눗셈 불가
    if ((spanEnd - spanStart).distance < _samePositionDistance) {
      return spanStart;
    }
    final knotBefore = 0.0;
    final knotStart = knotBefore + _knotInterval(controlBefore, spanStart);
    final knotEnd = knotStart + _knotInterval(spanStart, spanEnd);
    final knotAfter = knotEnd + _knotInterval(spanEnd, controlAfter);
    final knot = knotStart + (knotEnd - knotStart) * spanFraction;

    final firstBlendA = _blend(
      controlBefore,
      spanStart,
      knotBefore,
      knotStart,
      knot,
    );
    final firstBlendB = _blend(spanStart, spanEnd, knotStart, knotEnd, knot);
    final firstBlendC = _blend(spanEnd, controlAfter, knotEnd, knotAfter, knot);
    final secondBlendA = _blend(
      firstBlendA,
      firstBlendB,
      knotBefore,
      knotEnd,
      knot,
    );
    final secondBlendB = _blend(
      firstBlendB,
      firstBlendC,
      knotStart,
      knotAfter,
      knot,
    );
    return _blend(secondBlendA, secondBlendB, knotStart, knotEnd, knot);
  }

  /// 두 제어점 사이 매듭 간격: 거리^alpha
  static double _knotInterval(Offset from, Offset to) =>
      math.pow((to - from).distance, _centripetalAlpha).toDouble();

  /// 매듭 구간 [fromKnot, toKnot]에서 knot 위치의 두 점 가중 합
  static Offset _blend(
    Offset from,
    Offset to,
    double fromKnot,
    double toKnot,
    double knot,
  ) {
    final knotRange = toKnot - fromKnot;
    return from * ((toKnot - knot) / knotRange) +
        to * ((knot - fromKnot) / knotRange);
  }
}
