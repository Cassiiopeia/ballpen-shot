import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';

/// 영상 위 부가 요소 (샷 단위, 선 스타일과 별개라 프리셋·기본 스타일에 섞이지 않음): 표식(타석·타깃)
@immutable
class ShotOverlay {
  const ShotOverlay({this.markers = ShotMarkerSettings.hidden});

  /// 모두 꺼짐 (키 없는 옛 저장본)
  static const ShotOverlay none = ShotOverlay();

  // JSON 키
  static const String _markersKey = 'markers';

  final ShotMarkerSettings markers;

  bool get isNone => this == none;

  ShotOverlay copyWith({ShotMarkerSettings? markers}) =>
      ShotOverlay(markers: markers ?? this.markers);

  Map<String, Object?> toJson() => <String, Object?>{
    _markersKey: markers.toJson(),
  };

  /// JSON > 부가 요소 (객체가 아니면 모두 꺼짐)
  static ShotOverlay fromJson(Object? json) {
    if (json is! Map) return none;
    return ShotOverlay(markers: ShotMarkerSettings.fromJson(json[_markersKey]));
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotOverlay && other.markers == markers;

  @override
  int get hashCode => markers.hashCode;
}
