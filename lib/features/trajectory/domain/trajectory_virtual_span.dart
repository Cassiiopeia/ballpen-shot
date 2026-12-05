import 'package:flutter/foundation.dart';

/// 가상 구간 (#177): 공이 안 보여 추정으로 이은 시각 구간 [start, end] (옅게 그림, 정확도 지표에서 제외)
@immutable
class TrajectoryVirtualSpan {
  const TrajectoryVirtualSpan({required this.start, required this.end});

  // JSON 키 (마이크로초)
  static const String _startKey = 'startMicroseconds';
  static const String _endKey = 'endMicroseconds';

  final Duration start;
  final Duration end;

  /// 구간 안쪽 시각인지 (양 끝은 관측 점이라 제외)
  bool isStrictlyInside(Duration time) => time > start && time < end;

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    _endKey: end.inMicroseconds,
  };

  /// JSON > 구간 (숫자가 아니거나 끝이 시작보다 앞이면 null)
  static TrajectoryVirtualSpan? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? startValue = json[_startKey];
    final Object? endValue = json[_endKey];
    if (startValue is! num ||
        endValue is! num ||
        !startValue.isFinite ||
        !endValue.isFinite ||
        endValue < startValue) {
      return null;
    }
    return TrajectoryVirtualSpan(
      start: Duration(microseconds: startValue.round()),
      end: Duration(microseconds: endValue.round()),
    );
  }

  /// JSON 목록 > 구간 목록 (읽을 수 없는 항목은 건너뜀, 목록이 아니면 빈 목록)
  static List<TrajectoryVirtualSpan> listFromJson(Object? json) =>
      <TrajectoryVirtualSpan>[
        if (json is List)
          for (final Object? value in json) ?fromJson(value),
      ];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryVirtualSpan &&
          other.start == start &&
          other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
