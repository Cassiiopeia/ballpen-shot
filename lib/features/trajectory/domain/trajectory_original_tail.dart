import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 착지를 옮기기 전의 처음 선: 착지 이동은 늘 이 선에서 다시 계산하고, 제자리로 되돌리면 그대로 복원
@immutable
class TrajectoryOriginalTail {
  const TrajectoryOriginalTail({
    required this.tail,
    required this.points,
    this.stretchAspectRatio,
  });

  /// base 의 꼬리 > 처음 선
  factory TrajectoryOriginalTail.of(
    List<TrajectoryPoint> basePoints,
    TrajectoryExtrapolatedTail tail, {
    double? stretchAspectRatio,
  }) => TrajectoryOriginalTail(
    tail: tail,
    points: <TrajectoryPoint>[
      for (final TrajectoryPoint point in basePoints)
        if (tail.isExtrapolated(point.time)) point,
    ],
    stretchAspectRatio: stretchAspectRatio,
  );

  // JSON 키
  static const String _tailKey = 'tail';
  static const String _pointsKey = 'points';
  static const String _stretchAspectRatioKey = 'stretchAspectRatio';

  // 처음 꼬리와 꼬리 점 (처음 꼬리는 original 을 갖지 않음)
  final TrajectoryExtrapolatedTail tail;
  final List<TrajectoryPoint> points;

  // 처음 선을 늘여 그린 타구의 영상 가로/세로 (null = 다른 방식으로 그린 꼬리, 선은 점에서 계산)
  final double? stretchAspectRatio;

  Map<String, Object?> toJson() => <String, Object?>{
    _tailKey: tail.toJson(),
    _pointsKey: <Object?>[
      for (final TrajectoryPoint point in points) point.toJson(),
    ],
    if (stretchAspectRatio case final double ratio)
      _stretchAspectRatioKey: ratio,
  };

  /// JSON > 처음 선 (읽을 수 없으면 null = 지금 선이 처음 선)
  static TrajectoryOriginalTail? fromJson(Object? json) {
    if (json is! Map) return null;
    final TrajectoryExtrapolatedTail? tail =
        TrajectoryExtrapolatedTail.fromJson(json[_tailKey]);
    final Object? pointValues = json[_pointsKey];
    if (tail == null || pointValues is! List) return null;
    final List<TrajectoryPoint> points = <TrajectoryPoint>[
      for (final Object? pointJson in pointValues)
        ?TrajectoryPoint.fromJson(pointJson),
    ];
    final Object? ratio = json[_stretchAspectRatioKey];
    return points.isEmpty
        ? null
        : TrajectoryOriginalTail(
            tail: tail,
            points: List<TrajectoryPoint>.unmodifiable(points),
            stretchAspectRatio: ratio is num && ratio > 0 && ratio.isFinite
                ? ratio.toDouble()
                : null,
          );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryOriginalTail &&
          other.tail == tail &&
          other.stretchAspectRatio == stretchAspectRatio &&
          listEquals(other.points, points);

  @override
  int get hashCode =>
      Object.hash(tail, stretchAspectRatio, Object.hashAll(points));
}
