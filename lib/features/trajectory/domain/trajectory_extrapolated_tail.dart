import 'package:flutter/foundation.dart';

/// 물리 외삽 꼬리 (#249): 이 시각 뒤 점은 원근 비행 맞춤으로 이은 정점·하강·착지 (관측 아님)
/// 정확도 지표에서 제외, 착지까지 닿았으면 끝에 착지 표시 (편집에서 착지를 옮기거나 예측을 지울 수 있음)
@immutable
class TrajectoryExtrapolatedTail {
  const TrajectoryExtrapolatedTail({
    required this.start,
    required this.isLandingReached,
    this.isLandingMoved = false,
    this.isPredictionRemoved = false,
  });

  // JSON 키 (외삽 시작 시각 마이크로초, 착지 도달, 사용자가 옮긴 착지, 사용자가 지운 예측)
  static const String _startKey = 'extrapolatedFromMicroseconds';
  static const String _isLandingReachedKey = 'isLandingReached';
  static const String _isLandingMovedKey = 'isLandingMoved';

  static const String _isPredictionRemovedKey = 'isPredictionRemoved';

  // 마지막 관측 점 시각 (이 시각 뒤 점이 외삽)
  final Duration start;

  // 꼬리가 지면 착지까지 닿음 (짧게 자른 꼬리는 false)
  final bool isLandingReached;

  // 편집에서 착지 손잡이를 끌어 꼬리를 휘거나 붙인 상태 (키 없는 이전 저장본은 false)
  final bool isLandingMoved;

  // 사용자가 예측 구간을 지움: 외삽 점 없음, 자동 예측 대상 아님 (#371, 키 없는 이전 저장본은 false)
  final bool isPredictionRemoved;

  bool isExtrapolated(Duration time) => !isPredictionRemoved && time > start;

  /// 편집에서 옮긴 착지 (사용자가 정한 끝이라 착지까지 닿은 꼬리로 봄)
  TrajectoryExtrapolatedTail withLandingMoved() => TrajectoryExtrapolatedTail(
    start: start,
    isLandingReached: true,
    isLandingMoved: true,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    if (isLandingReached) _isLandingReachedKey: true,
    if (isLandingMoved) _isLandingMovedKey: true,
    if (isPredictionRemoved) _isPredictionRemovedKey: true,
  };

  /// JSON > 꼬리 (읽을 수 없으면 null)
  static TrajectoryExtrapolatedTail? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? startValue = json[_startKey];
    if (startValue is! num || !startValue.isFinite) return null;
    return TrajectoryExtrapolatedTail(
      start: Duration(microseconds: startValue.round()),
      isLandingReached: json[_isLandingReachedKey] == true,
      isLandingMoved: json[_isLandingMovedKey] == true,
      isPredictionRemoved: json[_isPredictionRemovedKey] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryExtrapolatedTail &&
          other.start == start &&
          other.isLandingReached == isLandingReached &&
          other.isLandingMoved == isLandingMoved &&
          other.isPredictionRemoved == isPredictionRemoved;

  @override
  int get hashCode =>
      Object.hash(start, isLandingReached, isLandingMoved, isPredictionRemoved);
}
