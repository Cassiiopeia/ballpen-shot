import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 샷 편집 내용: 궤적 점, 스타일, 프리셋 선택, 좌우 반전
@immutable
class ShotContent {
  const ShotContent({
    this.points = const <TrajectoryPoint>[],
    required this.style,
    this.selectedPresetId,
    this.isMirrored = false,
  });

  // JSON 키
  static const String _pointsKey = 'points';
  static const String _styleKey = 'style';
  static const String _selectedPresetIdKey = 'selectedPresetId';
  static const String _isMirroredKey = 'isMirrored';

  /// 시간순 정렬 유지
  final List<TrajectoryPoint> points;
  final TrajectoryStyle style;

  /// 스타일을 직접 바꿨으면 null
  final String? selectedPresetId;
  final bool isMirrored;

  /// 저장 대상 비교: 점, 스타일, 좌우 반전 (프리셋 선택 표시는 제외)
  bool hasSameEditAs(ShotContent other) =>
      listEquals(points, other.points) &&
      style == other.style &&
      isMirrored == other.isMirrored;

  Map<String, Object?> toJson() => <String, Object?>{
    _pointsKey: <Object?>[
      for (final TrajectoryPoint point in points) point.toJson(),
    ],
    _styleKey: style.toJson(),
    _selectedPresetIdKey: selectedPresetId,
    _isMirroredKey: isMirrored,
  };

  /// JSON > 편집 내용 (읽을 수 없는 점은 건너뜀, 빠진 값은 기본값, 점은 시간순 정렬)
  factory ShotContent.fromJson(Map<Object?, Object?> json) {
    final Object? pointValues = json[_pointsKey];
    final Object? selectedPresetIdValue = json[_selectedPresetIdKey];
    final List<TrajectoryPoint> points =
        <TrajectoryPoint>[
          if (pointValues is List)
            for (final Object? pointValue in pointValues)
              ?TrajectoryPoint.fromJson(pointValue),
        ]..sort(
          (TrajectoryPoint first, TrajectoryPoint second) =>
              first.time.compareTo(second.time),
        );
    return ShotContent(
      points: points,
      style: TrajectoryStyle.fromJson(json[_styleKey]),
      selectedPresetId: selectedPresetIdValue is String
          ? selectedPresetIdValue
          : null,
      isMirrored: json[_isMirroredKey] == true,
    );
  }
}
