import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';

/// 영상 위 부가 요소 (샷 단위, 선 스타일과 별개라 프리셋·기본 스타일에 섞이지 않음): 표식(타석·타깃), 수치(비행 시간), 스코어 표시
@immutable
class ShotOverlay {
  const ShotOverlay({
    this.markers = ShotMarkerSettings.hidden,
    this.numbers = ShotNumberSettings.hidden,
    this.scorecard = ShotScorecard.empty,
  });

  /// 모두 꺼짐 (키 없는 옛 저장본)
  static const ShotOverlay none = ShotOverlay();

  // JSON 키
  static const String _markersKey = 'markers';
  static const String _numbersKey = 'numbers';
  static const String _scorecardKey = 'scorecard';

  final ShotMarkerSettings markers;
  final ShotNumberSettings numbers;
  final ShotScorecard scorecard;

  bool get isNone => this == none;

  ShotOverlay copyWith({
    ShotMarkerSettings? markers,
    ShotNumberSettings? numbers,
    ShotScorecard? scorecard,
  }) => ShotOverlay(
    markers: markers ?? this.markers,
    numbers: numbers ?? this.numbers,
    scorecard: scorecard ?? this.scorecard,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    _markersKey: markers.toJson(),
    _numbersKey: numbers.toJson(),
    if (scorecard != ShotScorecard.empty) _scorecardKey: scorecard.toJson(),
  };

  /// JSON > 부가 요소 (객체가 아니면 모두 꺼짐)
  static ShotOverlay fromJson(Object? json) {
    if (json is! Map) return none;
    return ShotOverlay(
      markers: ShotMarkerSettings.fromJson(json[_markersKey]),
      numbers: ShotNumberSettings.fromJson(json[_numbersKey]),
      scorecard: ShotScorecard.fromJson(json[_scorecardKey]),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotOverlay &&
          other.markers == markers &&
          other.numbers == numbers &&
          other.scorecard == scorecard;

  @override
  int get hashCode => Object.hash(markers, numbers, scorecard);
}
