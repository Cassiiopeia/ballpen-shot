import 'package:flutter/foundation.dart';

/// 거리 단위: meter 미터, yard 야드
enum DistanceUnit {
  meter,
  yard;

  // 1야드 = 0.9144미터
  static const double _metersPerYard = 0.9144;

  /// 이 단위 값 > 미터
  double toMeters(double distanceInUnit) => switch (this) {
    DistanceUnit.meter => distanceInUnit,
    DistanceUnit.yard => distanceInUnit * _metersPerYard,
  };

  /// 미터 > 이 단위 값
  double fromMeters(double meters) => switch (this) {
    DistanceUnit.meter => meters,
    DistanceUnit.yard => meters / _metersPerYard,
  };

  /// 저장 이름 > 단위 (모르는 이름이면 null)
  static DistanceUnit? fromName(Object? name) {
    for (final DistanceUnit unit in DistanceUnit.values) {
      if (unit.name == name) return unit;
    }
    return null;
  }
}

/// 사용자가 입력한 거리: 입력한 단위와 함께 저장 (단위를 바꿔 보여도 원래 값은 그대로)
@immutable
class FlightDistance {
  const FlightDistance({required this.distance, required this.unit});

  // JSON 키
  static const String _distanceKey = 'value';
  static const String _unitKey = 'unit';

  // 입력 상한 (단위 무관, 넘으면 깨진 값으로 봄)
  static const double maximumDistance = 9999;

  /// 입력한 숫자 (0 초과, maximumDistance 이하)
  final double distance;
  final DistanceUnit unit;

  /// 보여 줄 단위의 값
  double distanceIn(DistanceUnit displayUnit) => displayUnit == unit
      ? distance
      : displayUnit.fromMeters(unit.toMeters(distance));

  /// 거리 값이 저장할 수 있는 범위인지
  static bool isValidDistance(double distance) =>
      distance.isFinite && distance > 0 && distance <= maximumDistance;

  Map<String, Object?> toJson() => <String, Object?>{
    _distanceKey: distance,
    _unitKey: unit.name,
  };

  /// JSON > 거리 (객체가 아니거나, 숫자가 범위 밖이거나, 모르는 단위면 null = 표시 없음)
  static FlightDistance? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? distanceValue = json[_distanceKey];
    final DistanceUnit? unit = DistanceUnit.fromName(json[_unitKey]);
    if (distanceValue is! num ||
        unit == null ||
        !isValidDistance(distanceValue.toDouble())) {
      return null;
    }
    return FlightDistance(distance: distanceValue.toDouble(), unit: unit);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FlightDistance &&
          other.distance == distance &&
          other.unit == unit;

  @override
  int get hashCode => Object.hash(distance, unit);
}
