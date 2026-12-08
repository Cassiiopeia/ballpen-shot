import 'package:flutter/foundation.dart';

/// 영상 위 수치 설정 (샷 단위): 비행 시간 켬
/// 비거리는 타구마다 입력값이 있으면 표시 (BallFlight.carryDistance), 단위는 앱 한 설정
@immutable
class ShotNumberSettings {
  const ShotNumberSettings({this.isFlightTimeVisible = false});

  /// 꺼짐
  static const ShotNumberSettings hidden = ShotNumberSettings();

  // JSON 키
  static const String _isFlightTimeVisibleKey = 'isFlightTimeVisible';

  final bool isFlightTimeVisible;

  ShotNumberSettings copyWith({bool? isFlightTimeVisible}) =>
      ShotNumberSettings(
        isFlightTimeVisible: isFlightTimeVisible ?? this.isFlightTimeVisible,
      );

  Map<String, Object?> toJson() => <String, Object?>{
    _isFlightTimeVisibleKey: isFlightTimeVisible,
  };

  /// JSON > 설정 (객체가 아니거나 형이 다르면 꺼짐)
  static ShotNumberSettings fromJson(Object? json) {
    if (json is! Map) return hidden;
    return ShotNumberSettings(
      isFlightTimeVisible: json[_isFlightTimeVisibleKey] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotNumberSettings &&
          other.isFlightTimeVisible == isFlightTimeVisible;

  @override
  int get hashCode => isFlightTimeVisible.hashCode;
}
