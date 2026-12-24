import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/air_path_smoother.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';

/// 점을 그대로 지나는 경로: 땅볼은 Catmull-Rom, 관측 경로는 곡률 부호가 안 바뀌게 평활한 점을 지나는 자연 3차 스플라인, 매개변수 0..1은 경로 길이 비율
class FollowedPath implements TrajectoryPath {
  FollowedPath._(this.samples, this._lengths, this.knotParameters);

  /// positions: 2개 이상 (땅볼: 점 사이를 Catmull-Rom으로)
  factory FollowedPath.through(List<Offset> positions) =>
      FollowedPath._fromSpans(
        positions,
        _samplesPerSpan,
        (int span, double ratio) => _interpolate(positions, span, ratio),
      );

  /// positions: 2개 이상 (관측 경로에서 고른 점) > 평활(AirPathSmoother, 곡률 부호 변화 0회) > 자연 3차 스플라인, 점 사이 거리 매개변수
  /// 평활은 허용 오차 안에서만 점을 옮겨 S자 혹을 펴고, 한 방향 곡선으로 설명 안 되는 경로는 그대로 지남
  factory FollowedPath.smoothThrough(List<Offset> rawPositions) =>
      _smoothSplineThrough(
        AirPathSmoother.smooth(
          rawPositions,
          (List<Offset> candidate) => _smoothSplineThrough(candidate).samples,
        ),
      );

  /// smoothThrough 곡선이 S자가 되지 않게 점을 옮김 (heldIndexes 는 그대로, 양끝 포함, #645)
  /// 평활 > 그래도 S자면 고정 점만 지나는 곡선 위에 나머지를 올림
  static List<Offset> toOneBend(List<Offset> positions, Set<int> heldIndexes) {
    final List<Offset> smoothed = AirPathSmoother.smoothHolding(
      positions,
      heldIndexes,
      (List<Offset> candidate) => _smoothSplineThrough(candidate).samples,
    );
    final bool isOneBend =
        AirPathSmoother.countCurvatureSignChanges(
          _smoothSplineThrough(smoothed).samples,
        ) ==
        0;
    return isOneBend ? smoothed : _placeOnHeldCurve(positions, heldIndexes);
  }

  /// 고정 점을 지나는 스플라인 위에 나머지 점을 원래 거리 비율대로 놓음
  static List<Offset> _placeOnHeldCurve(
    List<Offset> positions,
    Set<int> heldIndexes,
  ) {
    final List<int> held = heldIndexes.toList()..sort();
    final FollowedPath curve = _smoothSplineThrough(<Offset>[
      for (final int index in held) positions[index],
    ]);
    final List<double> lengths = <double>[0];
    for (int index = 1; index < positions.length; index++) {
      lengths.add(
        lengths.last + _nonZeroLength(positions[index] - positions[index - 1]),
      );
    }
    final List<Offset> placed = List<Offset>.of(positions);
    for (int span = 0; span < held.length - 1; span++) {
      final int start = held[span];
      final int end = held[span + 1];
      final double startParameter = curve.knotParameters[span];
      final double parameterSpan =
          curve.knotParameters[span + 1] - startParameter;
      for (int index = start + 1; index < end; index++) {
        final double ratio =
            (lengths[index] - lengths[start]) / (lengths[end] - lengths[start]);
        placed[index] = curve.positionAt(
          startParameter + parameterSpan * ratio,
        );
      }
    }
    return placed;
  }

  static FollowedPath _smoothSplineThrough(List<Offset> positions) {
    final List<double> spanLengths = <double>[
      for (int span = 0; span < positions.length - 1; span++)
        _nonZeroLength(positions[span + 1] - positions[span]),
    ];
    final List<Offset> secondDerivatives = _solveNaturalSecondDerivatives(
      positions,
      spanLengths,
    );
    return FollowedPath._fromSpans(positions, _smoothSamplesPerSpan, (
      int span,
      double ratio,
    ) {
      final double before = 1 - ratio;
      final double spanLength = spanLengths[span];
      return positions[span] * before +
          positions[span + 1] * ratio +
          (secondDerivatives[span] * (before * before * before - before) +
                  secondDerivatives[span + 1] *
                      (ratio * ratio * ratio - ratio)) *
              (spanLength * spanLength / 6);
    });
  }

  /// 구간마다 samplesPerSpan칸 표본 > 누적 길이·점별 매개변수
  factory FollowedPath._fromSpans(
    List<Offset> positions,
    int samplesPerSpan,
    Offset Function(int span, double ratio) interpolate,
  ) {
    final List<Offset> samples = <Offset>[positions.first];
    final List<double> lengths = <double>[0];
    final List<double> knotLengths = <double>[0];
    for (int span = 0; span < positions.length - 1; span++) {
      for (int step = 1; step <= samplesPerSpan; step++) {
        final Offset sample = interpolate(span, step / samplesPerSpan);
        lengths.add(lengths.last + (sample - samples.last).distance);
        samples.add(sample);
      }
      knotLengths.add(lengths.last);
    }
    final double totalLength = lengths.last;
    return FollowedPath._(
      List<Offset>.unmodifiable(samples),
      lengths,
      List<double>.unmodifiable(<double>[
        for (final double length in knotLengths)
          totalLength == 0 ? 0.0 : length / totalLength,
      ]),
    );
  }

  static const int _samplesPerSpan = 12;
  // 관측 경로는 점이 적고 구간이 길어 정점 접힘이 각져 보이지 않게 더 잘게
  static const int _smoothSamplesPerSpan = 48;
  // 같은 위치 점 사이 거리 하한 (0 나눗셈 방지, 정규화 좌표)
  static const double _minimumSpanLength = 1e-9;

  // 점 구간을 나눈 표본
  final List<Offset> samples;
  // 표본별 출발점부터의 길이
  final List<double> _lengths;
  // 입력 점별 매개변수
  final List<double> knotParameters;

  @override
  Offset positionAt(double parameter) {
    final double target = parameter.clamp(0.0, 1.0) * _lengths.last;
    int low = 0;
    int high = _lengths.length - 1;
    while (high - low > 1) {
      final int middle = (low + high) ~/ 2;
      if (_lengths[middle] < target) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final double spanLength = _lengths[high] - _lengths[low];
    return Offset.lerp(
      samples[low],
      samples[high],
      spanLength == 0 ? 0 : (target - _lengths[low]) / spanLength,
    )!;
  }

  /// 구간 span의 비율 ratio 위치 (양 끝 구간은 끝점을 한 번 더 씀)
  static Offset _interpolate(List<Offset> positions, int span, double ratio) {
    final Offset before = positions[span == 0 ? 0 : span - 1];
    final Offset start = positions[span];
    final Offset end = positions[span + 1];
    final Offset after =
        positions[span + 2 < positions.length ? span + 2 : span + 1];
    final double squared = ratio * ratio;
    return (start * 2 +
            (end - before) * ratio +
            (before * 2 - start * 5 + end * 4 - after) * squared +
            (start * 3 - before - end * 3 + after) * (squared * ratio)) *
        0.5;
  }

  static double _nonZeroLength(Offset delta) =>
      delta.distance < _minimumSpanLength ? _minimumSpanLength : delta.distance;

  /// 자연 3차 스플라인 점별 2차 도함수 (양 끝 0, 삼중 대각 연립을 Thomas 소거로)
  static List<Offset> _solveNaturalSecondDerivatives(
    List<Offset> positions,
    List<double> spanLengths,
  ) {
    final int count = positions.length;
    final List<Offset> secondDerivatives = List<Offset>.filled(
      count,
      Offset.zero,
    );
    if (count < 3) return secondDerivatives;
    // 안쪽 점 i(1..count-2): h(i-1)·M(i-1) + 2(h(i-1)+h(i))·M(i) + h(i)·M(i+1) = 6·(기울기 차)
    final List<double> upper = List<double>.filled(count, 0);
    final List<Offset> right = List<Offset>.filled(count, Offset.zero);
    for (int index = 1; index < count - 1; index++) {
      final double lowerLength = spanLengths[index - 1];
      final double upperLength = spanLengths[index];
      final Offset slopeChange =
          (positions[index + 1] - positions[index]) / upperLength -
          (positions[index] - positions[index - 1]) / lowerLength;
      final double diagonal =
          2 * (lowerLength + upperLength) - lowerLength * upper[index - 1];
      upper[index] = upperLength / diagonal;
      right[index] =
          (slopeChange * 6 - right[index - 1] * lowerLength) / diagonal;
    }
    for (int index = count - 2; index >= 1; index--) {
      secondDerivatives[index] =
          right[index] - secondDerivatives[index + 1] * upper[index];
    }
    return secondDerivatives;
  }
}
