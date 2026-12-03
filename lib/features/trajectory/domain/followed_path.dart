import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';

/// 점을 그대로 지나는 경로(땅볼): Catmull-Rom 곡선, 매개변수 0..1은 경로 길이 비율
class FollowedPath implements TrajectoryPath {
  FollowedPath._(this.samples, this._lengths, this.knotParameters);

  /// positions: 2개 이상
  factory FollowedPath.through(List<Offset> positions) {
    final List<Offset> samples = <Offset>[positions.first];
    final List<double> lengths = <double>[0];
    final List<double> knotLengths = <double>[0];
    for (int span = 0; span < positions.length - 1; span++) {
      for (int step = 1; step <= _samplesPerSpan; step++) {
        final Offset sample = _interpolate(
          positions,
          span,
          step / _samplesPerSpan,
        );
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
}
