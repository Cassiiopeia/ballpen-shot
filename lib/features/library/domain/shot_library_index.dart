import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/legacy_preset_landing_effect.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 보관함 색인: 샷 목록, 최근 삭제 목록, 읽지 못한 원본, 기본 스타일, 스키마 버전
/// 삭제 > 파일은 그대로, shots 에서 trashedShots 로 옮김 (색인 쓰기 1번)
@immutable
class ShotLibraryIndex {
  const ShotLibraryIndex({
    this.shots = const <Shot>[],
    this.unreadableShotValues = const <Object?>[],
    this.trashedShots = const <TrashedShot>[],
    this.unreadableTrashedValues = const <Object?>[],
    this.defaultStyle,
    this.isRecovered = false,
  });

  static const ShotLibraryIndex empty = ShotLibraryIndex();

  // 색인 파일 형식 버전 (형식이 바뀌면 올림): 1 샷마다 궤적 하나(points), 2 샷마다 타구 여러 개(flights),
  // 3 샷마다 자동 분석 기록(analysis, 없으면 분석 기록 없음), 4 착지 효과는 직접 고른 것만 (#764)
  static const int currentSchemaVersion = 4;

  // JSON 키
  static const String schemaVersionKey = 'schemaVersion';
  static const String _shotsKey = 'shots';
  static const String _defaultStyleKey = 'defaultStyle';
  // 최근 삭제 목록 (없으면 비어 있음, 없는 버전은 이 키를 무시)
  static const String _trashedShotsKey = 'trashedShots';

  final List<Shot> shots;

  /// 읽지 못한 샷의 원본 JSON: 다시 쓸 때 그대로 남김 (빠지면 그 샷 파일이 고아로 정리됨)
  final List<Object?> unreadableShotValues;

  /// 최근 삭제한 샷 (지운 순서)
  final List<TrashedShot> trashedShots;

  /// 읽지 못한 최근 삭제 항목의 원본 JSON: 그대로 남겨 파일 보존
  final List<Object?> unreadableTrashedValues;

  /// 색인이 깨져 이번 실행에 다시 만든 목록 (저장하지 않음, 화면 알림용)
  final bool isRecovered;

  /// 새 영상에 쓰는 스타일 (지정한 적 없으면 null)
  final TrajectoryStyle? defaultStyle;

  Shot? findShot(String shotId) {
    for (final Shot shot in shots) {
      if (shot.id == shotId) return shot;
    }
    return null;
  }

  ShotLibraryIndex withShotAdded(Shot shot) =>
      _copyWith(shots: <Shot>[...shots, shot]);

  /// 같은 id의 샷 교체 (없으면 그대로)
  ShotLibraryIndex withShotReplaced(Shot replacement) => _copyWith(
    shots: <Shot>[
      for (final Shot shot in shots)
        shot.id == replacement.id ? replacement : shot,
    ],
  );

  ShotLibraryIndex withoutShots(Set<String> shotIds) => _copyWith(
    shots: <Shot>[
      for (final Shot shot in shots)
        if (!shotIds.contains(shot.id)) shot,
    ],
  );

  /// 최근 삭제로 옮김 (없는 id 는 건너뜀)
  ShotLibraryIndex withShotsTrashed(Set<String> shotIds, DateTime now) =>
      withoutShots(shotIds)._copyWith(
        trashedShots: <TrashedShot>[
          ...trashedShots,
          for (final Shot shot in shots)
            if (shotIds.contains(shot.id))
              TrashedShot(shot: shot, deletedAt: now),
        ],
      );

  /// 되살리기: 만든 순서 자리에 다시 넣음 (최근 삭제에 없는 id 는 건너뜀)
  ShotLibraryIndex withShotsRestored(Set<String> shotIds) {
    final List<Shot> nextShots = List<Shot>.of(shots);
    for (final TrashedShot trashed in trashedShots) {
      final Shot shot = trashed.shot;
      if (!shotIds.contains(shot.id) || findShot(shot.id) != null) continue;
      final int laterPosition = nextShots.indexWhere(
        (Shot other) => other.createdAt.isAfter(shot.createdAt),
      );
      nextShots.insert(
        laterPosition < 0 ? nextShots.length : laterPosition,
        shot,
      );
    }
    return withoutTrashed(shotIds)._copyWith(shots: nextShots);
  }

  ShotLibraryIndex withoutTrashed(Set<String> shotIds) => _copyWith(
    trashedShots: <TrashedShot>[
      for (final TrashedShot trashed in trashedShots)
        if (!shotIds.contains(trashed.shot.id)) trashed,
    ],
  );

  ShotLibraryIndex withTrashedReplaced(List<TrashedShot> replacements) =>
      _copyWith(trashedShots: replacements);

  ShotLibraryIndex withDefaultStyle(TrajectoryStyle style) =>
      _copyWith(defaultStyle: style);

  ShotLibraryIndex _copyWith({
    List<Shot>? shots,
    List<TrashedShot>? trashedShots,
    TrajectoryStyle? defaultStyle,
  }) => ShotLibraryIndex(
    shots: shots ?? this.shots,
    unreadableShotValues: unreadableShotValues,
    trashedShots: trashedShots ?? this.trashedShots,
    unreadableTrashedValues: unreadableTrashedValues,
    defaultStyle: defaultStyle ?? this.defaultStyle,
    isRecovered: isRecovered,
  );

  static Shot? _readShotOrNull(Object? shotValue) {
    try {
      return Shot.fromJson(shotValue);
    } catch (_) {
      return null;
    }
  }

  static TrashedShot? _readTrashedOrNull(Object? trashedValue) {
    try {
      return TrashedShot.fromJson(trashedValue);
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
    schemaVersionKey: currentSchemaVersion,
    _defaultStyleKey: defaultStyle?.toJson(),
    _shotsKey: <Object?>[
      for (final Shot shot in shots) shot.toJson(),
      for (final Object? shotValue in unreadableShotValues)
        _toEncodable(shotValue),
    ],
    if (trashedShots.isNotEmpty || unreadableTrashedValues.isNotEmpty)
      _trashedShotsKey: <Object?>[
        for (final TrashedShot trashed in trashedShots) trashed.toJson(),
        for (final Object? trashedValue in unreadableTrashedValues)
          _toEncodable(trashedValue),
      ],
  };

  /// 다시 쓸 수 없는 원본(넘치는 수)은 글로 남김: 저장이 막히지 않고 id 가 남아 파일 보존
  static Object? _toEncodable(Object? shotValue) {
    try {
      jsonEncode(shotValue);
      return shotValue;
    } on JsonUnsupportedObjectError {
      return <String, Object?>{'unreadable': shotValue.toString()};
    }
  }

  /// JSON > 색인 (읽을 수 없는 샷은 원본 보관, 최상위가 객체가 아니거나 shots 가 목록이 아니면 FormatException)
  factory ShotLibraryIndex.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('shot index root is not an object');
    }
    final Object? shotValues = json[_shotsKey];
    if (shotValues != null && shotValues is! List) {
      throw const FormatException('shot index shots is not a list');
    }
    // 형식 3 이하: 옛 프리셋이 켜 둔 착지 효과 끄기
    final Object? versionValue = json[schemaVersionKey];
    final bool hasPresetLandingEffects =
        (versionValue is int ? versionValue : 1) < 4;
    TrajectoryStyle readStyle(TrajectoryStyle style) => hasPresetLandingEffects
        ? LegacyPresetLandingEffect.turnOff(style)
        : style;
    final List<Shot> shots = <Shot>[];
    final List<Object?> unreadableShotValues = <Object?>[];
    for (final Object? shotValue
        in (shotValues as List<Object?>?) ?? <Object?>[]) {
      // 샷 하나의 오류는 그 샷만 뺌
      final Shot? shot = _readShotOrNull(shotValue);
      if (shot == null) {
        unreadableShotValues.add(shotValue);
      } else {
        shots.add(
          shot.copyWith(
            content: shot.content.copyWith(
              style: readStyle(shot.content.style),
            ),
          ),
        );
      }
    }
    // 최근 삭제: 목록이 아니면 원본째 보관 (읽기 실패로 파일이 정리되지 않게)
    final Object? trashedValues = json[_trashedShotsKey];
    final List<TrashedShot> trashedShots = <TrashedShot>[];
    final List<Object?> unreadableTrashedValues = <Object?>[];
    for (final Object? trashedValue
        in trashedValues is List<Object?>
            ? trashedValues
            : <Object?>[?trashedValues]) {
      final TrashedShot? trashed = _readTrashedOrNull(trashedValue);
      if (trashed == null) {
        unreadableTrashedValues.add(trashedValue);
      } else {
        trashedShots.add(trashed);
      }
    }
    final Object? defaultStyleValue = json[_defaultStyleKey];
    return ShotLibraryIndex(
      shots: shots,
      unreadableShotValues: unreadableShotValues,
      trashedShots: trashedShots,
      unreadableTrashedValues: unreadableTrashedValues,
      defaultStyle: defaultStyleValue is Map
          ? readStyle(TrajectoryStyle.fromJson(defaultStyleValue))
          : null,
    );
  }
}
