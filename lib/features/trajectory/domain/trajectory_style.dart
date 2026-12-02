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

/// 궤적 스타일: 색, 굵기, 질감, 꼬리, 선 끝, 효과, 원근, 잔상, 지면 페이드, 가장자리, 정점 색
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
    this.depthLevel = TrajectoryEffectLevel.off,
    this.streakLevel = TrajectoryEffectLevel.off,
    this.isFadeOutEnabled = false,
    this.hasBallMarker = false,
    this.isGroundFadeEnabled = true,
    this.hasEdge = false,
    this.peakColor,
  });

  // 굵기 범위와 기본값 (기준 폭 390에서의 논리 픽셀)
  static const double minimumThickness = 2;
  static const double maximumThickness = 14;
  static const double defaultThickness = 5;

  // 정점 색 전환 높이: 출발점 > 정점 높이 중 이 비율에 처음 도달하는 지점
  static const double peakColorStartHeightRatio = 0.75;

  static const TrajectoryStyle fallback = TrajectoryStyle(
    color: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
  );

  // JSON 키
  static const String _colorKey = 'color';
  static const String _gradientEndColorKey = 'gradientEndColor';
  static const String _thicknessKey = 'thickness';
  static const String _textureKey = 'texture';
  static const String _tailKey = 'tail';
  static const String _lineEndKey = 'lineEnd';
  static const String _glowLevelKey = 'glowLevel';
  static const String _shadowLevelKey = 'shadowLevel';
  static const String _depthLevelKey = 'depthLevel';
  static const String _streakLevelKey = 'streakLevel';
  static const String _isFadeOutEnabledKey = 'isFadeOutEnabled';
  static const String _hasBallMarkerKey = 'hasBallMarker';
  static const String _isGroundFadeEnabledKey = 'isGroundFadeEnabled';
  static const String _hasEdgeKey = 'hasEdge';
  static const String _peakColorKey = 'peakColor';

  final Color color;

  // null 단색, 값이 있으면 color > gradientEndColor 그라데이션
  final Color? gradientEndColor;
  final double thickness;
  final TrajectoryTexture texture;
  final TrajectoryTail tail;
  final TrajectoryLineEnd lineEnd;
  final TrajectoryEffectLevel glowLevel;
  final TrajectoryEffectLevel shadowLevel;

  // 원근: 멀어질수록(진행할수록) 가늘어지는 정도
  final TrajectoryEffectLevel depthLevel;

  // 속도 잔상: 재생 중 머리 뒤 밝은 구간의 길이와 세기
  final TrajectoryEffectLevel streakLevel;
  final bool isFadeOutEnabled;
  final bool hasBallMarker;

  // 지면 페이드: 출발 구간이 경로를 따라 투명 > 불투명 (볼펜·형광펜 질감)
  final bool isGroundFadeEnabled;

  // 가장자리: 저장 형식 하위 호환용으로 읽기만 유지, 그리기에는 쓰지 않음 (#88)
  final bool hasEdge;

  // 높이 기준 2색: null 꺼짐, 값이 있으면 정점 높이 75% 도달 전 color > 이후 peakColor (굵기 일정)
  final Color? peakColor;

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
    TrajectoryEffectLevel? depthLevel,
    TrajectoryEffectLevel? streakLevel,
    bool? isFadeOutEnabled,
    bool? hasBallMarker,
    bool? isGroundFadeEnabled,
    bool? hasEdge,
    Color? Function()? peakColor,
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
      depthLevel: depthLevel ?? this.depthLevel,
      streakLevel: streakLevel ?? this.streakLevel,
      isFadeOutEnabled: isFadeOutEnabled ?? this.isFadeOutEnabled,
      hasBallMarker: hasBallMarker ?? this.hasBallMarker,
      isGroundFadeEnabled: isGroundFadeEnabled ?? this.isGroundFadeEnabled,
      hasEdge: hasEdge ?? this.hasEdge,
      peakColor: peakColor == null ? this.peakColor : peakColor(),
    );
  }

  /// 색은 ARGB 32비트 정수, enum은 이름으로 기록
  Map<String, Object?> toJson() => <String, Object?>{
    _colorKey: color.toARGB32(),
    _gradientEndColorKey: gradientEndColor?.toARGB32(),
    _thicknessKey: thickness,
    _textureKey: texture.name,
    _tailKey: tail.name,
    _lineEndKey: lineEnd.name,
    _glowLevelKey: glowLevel.name,
    _shadowLevelKey: shadowLevel.name,
    _depthLevelKey: depthLevel.name,
    _streakLevelKey: streakLevel.name,
    _isFadeOutEnabledKey: isFadeOutEnabled,
    _hasBallMarkerKey: hasBallMarker,
    _isGroundFadeEnabledKey: isGroundFadeEnabled,
    _hasEdgeKey: hasEdge,
    _peakColorKey: peakColor?.toARGB32(),
  };

  /// JSON > 스타일 (모르는 enum 이름·빠진 값·형이 다른 값은 fallback 값)
  /// 지면 페이드·가장자리가 없는 옛 저장본: 지면 페이드 켬, 가장자리 끔
  /// 정점 색이 없는 옛 저장본: 2색 꺼짐
  factory TrajectoryStyle.fromJson(Object? json) {
    if (json is! Map) return fallback;
    final Object? colorValue = json[_colorKey];
    final Object? gradientEndColorValue = json[_gradientEndColorKey];
    final Object? thicknessValue = json[_thicknessKey];
    final Object? isFadeOutEnabledValue = json[_isFadeOutEnabledKey];
    final Object? hasBallMarkerValue = json[_hasBallMarkerKey];
    final Object? isGroundFadeEnabledValue = json[_isGroundFadeEnabledKey];
    final Object? hasEdgeValue = json[_hasEdgeKey];
    final Object? peakColorValue = json[_peakColorKey];
    return TrajectoryStyle(
      color: colorValue is int ? Color(colorValue) : fallback.color,
      gradientEndColor: gradientEndColorValue is int
          ? Color(gradientEndColorValue)
          : null,
      thickness: thicknessValue is num && thicknessValue.isFinite
          ? clampDouble(
              thicknessValue.toDouble(),
              minimumThickness,
              maximumThickness,
            )
          : defaultThickness,
      texture: _readEnum(
        TrajectoryTexture.values,
        json[_textureKey],
        fallback.texture,
      ),
      tail: _readEnum(TrajectoryTail.values, json[_tailKey], fallback.tail),
      lineEnd: _readEnum(
        TrajectoryLineEnd.values,
        json[_lineEndKey],
        fallback.lineEnd,
      ),
      glowLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_glowLevelKey],
        fallback.glowLevel,
      ),
      shadowLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_shadowLevelKey],
        fallback.shadowLevel,
      ),
      depthLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_depthLevelKey],
        fallback.depthLevel,
      ),
      streakLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_streakLevelKey],
        fallback.streakLevel,
      ),
      isFadeOutEnabled: isFadeOutEnabledValue is bool
          ? isFadeOutEnabledValue
          : fallback.isFadeOutEnabled,
      hasBallMarker: hasBallMarkerValue is bool
          ? hasBallMarkerValue
          : fallback.hasBallMarker,
      isGroundFadeEnabled: isGroundFadeEnabledValue is bool
          ? isGroundFadeEnabledValue
          : fallback.isGroundFadeEnabled,
      hasEdge: hasEdgeValue is bool ? hasEdgeValue : fallback.hasEdge,
      peakColor: peakColorValue is int ? Color(peakColorValue) : null,
    );
  }

  /// enum 이름 > 값 (모르는 이름은 기본값)
  static T _readEnum<T extends Enum>(
    List<T> enumValues,
    Object? name,
    T defaultValue,
  ) {
    for (final T enumValue in enumValues) {
      if (enumValue.name == name) return enumValue;
    }
    return defaultValue;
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
          other.depthLevel == depthLevel &&
          other.streakLevel == streakLevel &&
          other.isFadeOutEnabled == isFadeOutEnabled &&
          other.hasBallMarker == hasBallMarker &&
          other.isGroundFadeEnabled == isGroundFadeEnabled &&
          other.hasEdge == hasEdge &&
          other.peakColor == peakColor;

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
    depthLevel,
    streakLevel,
    isFadeOutEnabled,
    hasBallMarker,
    isGroundFadeEnabled,
    hasEdge,
    peakColor,
  );
}
