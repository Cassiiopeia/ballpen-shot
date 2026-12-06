import 'package:flutter/foundation.dart';

/// 물리 외삽 꼬리 (#249): 이 시각 뒤 점은 원근 비행 맞춤으로 이은 정점·하강·착지 (관측 아님)
/// 정확도 지표에서 제외, 착지까지 닿았으면 끝에 착지 표시
@immutable
class TrajectoryExtrapolatedTail {
  const TrajectoryExtrapolatedTail({
    required this.start,
    required this.isLandingReached,
  });

  // JSON 키 (외삽 시작 시각 마이크로초, 착지 도달)
  static const String _startKey = 'extrapolatedFromMicroseconds';
  static const String _isLandingReachedKey = 'isLandingReached';

  // 마지막 관측 점 시각 (이 시각 뒤 점이 외삽)
  final Duration start;

  // 꼬리가 지면 착지까지 닿음 (짧게 자른 꼬리는 false)
  final bool isLandingReached;

  bool isExtrapolated(Duration time) => time > start;

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    if (isLandingReached) _isLandingReachedKey: true,
  };

  /// JSON > 꼬리 (읽을 수 없으면 null)
  static TrajectoryExtrapolatedTail? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? startValue = json[_startKey];
    if (startValue is! num || !startValue.isFinite) return null;
    return TrajectoryExtrapolatedTail(
      start: Duration(microseconds: startValue.round()),
      isLandingReached: json[_isLandingReachedKey] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryExtrapolatedTail &&
          other.start == start &&
          other.isLandingReached == isLandingReached;

  @override
  int get hashCode => Object.hash(start, isLandingReached);
}
