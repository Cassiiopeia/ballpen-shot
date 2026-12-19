import 'dart:ui';

/// 꺾은선 길이: 전체 길이, 점별 누적 길이 비율
abstract final class TrajectoryPolylineLength {
  static double toLength(List<Offset> positions) {
    double length = 0;
    for (int index = 1; index < positions.length; index++) {
      length += (positions[index] - positions[index - 1]).distance;
    }
    return length;
  }

  /// 점별 누적 길이 비율 (0..1, 길이 0이면 점 순서 비율)
  static List<double> toRatios(List<Offset> positions) {
    final double total = toLength(positions);
    double length = 0;
    return <double>[
      for (int index = 0; index < positions.length; index++)
        total <= 0
            ? index / (positions.length - 1)
            : (length += index == 0
                      ? 0
                      : (positions[index] - positions[index - 1]).distance) /
                  total,
    ];
  }

  /// 오름차순 기준값 위 수의 선형 보간 (범위 밖은 끝값)
  static double interpolateNumber(
    List<double> keys,
    List<double> numbers,
    double key,
  ) => interpolate(keys, <Offset>[
    for (final double number in numbers) Offset(number, 0),
  ], key).dx;

  /// 누적 비율 목록(오름차순) 위 위치의 선형 보간 (범위 밖은 끝값)
  static Offset interpolate(
    List<double> ratios,
    List<Offset> offsets,
    double ratio,
  ) {
    for (int index = 1; index < ratios.length; index++) {
      if (ratio <= ratios[index]) {
        final double span = ratios[index] - ratios[index - 1];
        return Offset.lerp(
          offsets[index - 1],
          offsets[index],
          span <= 0 ? 1 : (ratio - ratios[index - 1]) / span,
        )!;
      }
    }
    return offsets.last;
  }
}
