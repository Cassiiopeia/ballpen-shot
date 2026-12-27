import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 손댄 선 저장 형식: 시각·x·y를 각각 2차 차분한 정수 배열 (등간격·매끈한 선이라 값이 작음)
/// {version, times(µs), x, y}, 좌표 단위 1/10000 (세로 1920px에서 0.1px 이내)
abstract final class TrajectoryShapedLineCodec {
  static const String _versionKey = 'version';
  static const String _timesKey = 'times';
  static const String _horizontalKey = 'x';
  static const String _verticalKey = 'y';
  static const int _version = 1;
  static const double _coordinateScale = 10000;

  /// 저장 자릿수로 반올림 (메모리의 선 = 다시 읽은 선, 재저장해도 그대로)
  static List<TrajectoryPoint> quantize(List<TrajectoryPoint> line) =>
      <TrajectoryPoint>[
        for (final TrajectoryPoint point in line)
          TrajectoryPoint(
            time: point.time,
            position: Offset(
              _toUnit(point.position.dx) / _coordinateScale,
              _toUnit(point.position.dy) / _coordinateScale,
            ),
          ),
      ];

  static Map<String, Object?> toJson(List<TrajectoryPoint> line) =>
      <String, Object?>{
        _versionKey: _version,
        _timesKey: _toDifferences(<int>[
          for (final TrajectoryPoint point in line) point.time.inMicroseconds,
        ]),
        _horizontalKey: _toDifferences(<int>[
          for (final TrajectoryPoint point in line) _toUnit(point.position.dx),
        ]),
        _verticalKey: _toDifferences(<int>[
          for (final TrajectoryPoint point in line) _toUnit(point.position.dy),
        ]),
      };

  /// 저장 값 > 선 (모르는 버전·깨진 값이면 빈 목록 = 점으로 계산)
  static List<TrajectoryPoint> fromJson(Object? json) {
    if (json is! Map || json[_versionKey] != _version) {
      return const <TrajectoryPoint>[];
    }
    final List<int>? times = _fromDifferences(json[_timesKey]);
    final List<int>? horizontals = _fromDifferences(json[_horizontalKey]);
    final List<int>? verticals = _fromDifferences(json[_verticalKey]);
    if (times == null ||
        horizontals?.length != times.length ||
        verticals?.length != times.length) {
      return const <TrajectoryPoint>[];
    }
    final List<TrajectoryPoint> line = <TrajectoryPoint>[
      for (int index = 0; index < times.length; index++)
        TrajectoryPoint(
          time: Duration(microseconds: times[index]),
          position: Offset(
            horizontals![index] / _coordinateScale,
            verticals![index] / _coordinateScale,
          ),
        ),
    ];
    const double limit = TrajectoryPoint.maximumNormalizedExtent;
    final bool isBroken = line.any(
      (TrajectoryPoint point) =>
          math.max(point.position.dx.abs(), point.position.dy.abs()) > limit,
    );
    return isBroken ? const <TrajectoryPoint>[] : line;
  }

  static int _toUnit(double coordinate) =>
      (coordinate * _coordinateScale).round();

  // [첫 값, 첫 간격, 간격의 변화...]
  static List<int> _toDifferences(List<int> values) {
    final List<int> differences = <int>[];
    int previous = 0;
    int previousStep = 0;
    for (int index = 0; index < values.length; index++) {
      final int step = values[index] - previous;
      differences.add(index < 2 ? step : step - previousStep);
      previous = values[index];
      previousStep = index == 0 ? 0 : step;
    }
    return differences;
  }

  static List<int>? _fromDifferences(Object? json) {
    if (json is! List) return null;
    final List<int> values = <int>[];
    int previous = 0;
    int previousStep = 0;
    for (int index = 0; index < json.length; index++) {
      final Object? difference = json[index];
      if (difference is! num || !difference.isFinite) return null;
      final int step = difference.round() + (index < 2 ? 0 : previousStep);
      previous += step;
      previousStep = index == 0 ? 0 : step;
      values.add(previous);
    }
    return values;
  }
}
