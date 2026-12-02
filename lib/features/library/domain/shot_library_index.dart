import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 보관함 색인: 샷 목록, 기본 스타일, 스키마 버전
@immutable
class ShotLibraryIndex {
  const ShotLibraryIndex({this.shots = const <Shot>[], this.defaultStyle});

  static const ShotLibraryIndex empty = ShotLibraryIndex();

  // 색인 파일 형식 버전 (형식이 바뀌면 올림): 1 샷마다 궤적 하나(points), 2 샷마다 타구 여러 개(flights),
  // 3 샷마다 자동 분석 기록(analysis, 없으면 분석 기록 없음)
  static const int currentSchemaVersion = 3;

  // JSON 키
  static const String schemaVersionKey = 'schemaVersion';
  static const String _shotsKey = 'shots';
  static const String _defaultStyleKey = 'defaultStyle';

  final List<Shot> shots;

  /// 새 영상에 쓰는 스타일 (지정한 적 없으면 null)
  final TrajectoryStyle? defaultStyle;

  Shot? findShot(String shotId) {
    for (final Shot shot in shots) {
      if (shot.id == shotId) return shot;
    }
    return null;
  }

  ShotLibraryIndex withShotAdded(Shot shot) => ShotLibraryIndex(
    shots: <Shot>[...shots, shot],
    defaultStyle: defaultStyle,
  );

  /// 같은 id의 샷 교체 (없으면 그대로)
  ShotLibraryIndex withShotReplaced(Shot replacement) => ShotLibraryIndex(
    shots: <Shot>[
      for (final Shot shot in shots)
        shot.id == replacement.id ? replacement : shot,
    ],
    defaultStyle: defaultStyle,
  );

  ShotLibraryIndex withoutShots(Set<String> shotIds) => ShotLibraryIndex(
    shots: <Shot>[
      for (final Shot shot in shots)
        if (!shotIds.contains(shot.id)) shot,
    ],
    defaultStyle: defaultStyle,
  );

  ShotLibraryIndex withDefaultStyle(TrajectoryStyle style) =>
      ShotLibraryIndex(shots: shots, defaultStyle: style);

  Map<String, Object?> toJson() => <String, Object?>{
    schemaVersionKey: currentSchemaVersion,
    _defaultStyleKey: defaultStyle?.toJson(),
    _shotsKey: <Object?>[for (final Shot shot in shots) shot.toJson()],
  };

  /// JSON > 색인 (읽을 수 없는 샷은 건너뜀, 최상위가 객체가 아니면 FormatException)
  factory ShotLibraryIndex.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('shot index root is not an object');
    }
    final Object? shotValues = json[_shotsKey];
    final Object? defaultStyleValue = json[_defaultStyleKey];
    return ShotLibraryIndex(
      shots: <Shot>[
        if (shotValues is List)
          for (final Object? shotValue in shotValues) ?Shot.fromJson(shotValue),
      ],
      defaultStyle: defaultStyleValue is Map
          ? TrajectoryStyle.fromJson(defaultStyleValue)
          : null,
    );
  }
}
