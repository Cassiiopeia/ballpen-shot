import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 선 질감: solid 볼펜, highlighter 형광펜, chalk 분필
enum TrajectoryTexture { solid, highlighter, chalk }

/// 꼬리 길이: full 전체 유지, long 긴 꼬리, short 짧은 꼬리
enum TrajectoryTail { full, long, short }

/// 선 끝: round 둥글게, tapered 꼬리 쪽으로 가늘어짐
enum TrajectoryLineEnd { round, tapered }

/// 효과 세기: off 끔, soft 약하게, strong 강하게
enum TrajectoryEffectLevel { off, soft, strong }

/// 궤적 스타일: 색, 굵기, 질감, 꼬리, 선 끝, 효과
@immutable
class TrajectoryStyle {
  const TrajectoryStyle({
    required this.color,
    this.gradientEndColor,
    this.thickness = defaultThickness,
    this.texture = TrajectoryTexture.solid,
    this.tail = TrajectoryTail.full,
    this.lineEnd = TrajectoryLineEnd.round,
    this.glowLevel = TrajectoryEffectLevel.off,
    this.shadowLevel = TrajectoryEffectLevel.off,
    this.isFadeOutEnabled = false,
    this.hasBallMarker = false,
  });

  // 굵기 범위와 기본값 (기준 폭 390에서의 논리 픽셀)
  static const double minimumThickness = 2;
  static const double maximumThickness = 14;
  static const double defaultThickness = 5;

  static const TrajectoryStyle fallback = TrajectoryStyle(
    color: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
  );

  final Color color;

  // null 단색, 값이 있으면 color > gradientEndColor 그라데이션
  final Color? gradientEndColor;
  final double thickness;
  final TrajectoryTexture texture;
  final TrajectoryTail tail;
  final TrajectoryLineEnd lineEnd;
  final TrajectoryEffectLevel glowLevel;
  final TrajectoryEffectLevel shadowLevel;
  final bool isFadeOutEnabled;
  final bool hasBallMarker;

  /// 일부 값만 바꾼 사본 (gradientEndColor는 `() => null`로 단색 복원)
  TrajectoryStyle copyWith({
    Color? color,
    Color? Function()? gradientEndColor,
    double? thickness,
    TrajectoryTexture? texture,
    TrajectoryTail? tail,
    TrajectoryLineEnd? lineEnd,
    TrajectoryEffectLevel? glowLevel,
    TrajectoryEffectLevel? shadowLevel,
    bool? isFadeOutEnabled,
    bool? hasBallMarker,
  }) {
    return TrajectoryStyle(
      color: color ?? this.color,
      gradientEndColor: gradientEndColor == null
          ? this.gradientEndColor
          : gradientEndColor(),
      thickness: thickness ?? this.thickness,
      texture: texture ?? this.texture,
      tail: tail ?? this.tail,
      lineEnd: lineEnd ?? this.lineEnd,
      glowLevel: glowLevel ?? this.glowLevel,
      shadowLevel: shadowLevel ?? this.shadowLevel,
      isFadeOutEnabled: isFadeOutEnabled ?? this.isFadeOutEnabled,
      hasBallMarker: hasBallMarker ?? this.hasBallMarker,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryStyle &&
          other.color == color &&
          other.gradientEndColor == gradientEndColor &&
          other.thickness == thickness &&
          other.texture == texture &&
          other.tail == tail &&
          other.lineEnd == lineEnd &&
          other.glowLevel == glowLevel &&
          other.shadowLevel == shadowLevel &&
          other.isFadeOutEnabled == isFadeOutEnabled &&
          other.hasBallMarker == hasBallMarker;

  @override
  int get hashCode => Object.hash(
    color,
    gradientEndColor,
    thickness,
    texture,
    tail,
    lineEnd,
    glowLevel,
    shadowLevel,
    isFadeOutEnabled,
    hasBallMarker,
  );
}
