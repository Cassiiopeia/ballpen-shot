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

/// 머리 효과: none 끔, ball 흰 공, flare 반짝이는 빛, sparks 흩어지는 불티
enum TrajectoryHeadEffect { none, ball, flare, sparks }

/// 착지 효과: none 끔, ripple 바닥에 퍼지는 고리, burst 짧은 빛줄기
enum TrajectoryLandingEffect { none, ripple, burst }

/// 선 모양: solid 실선, dotted 점선
enum TrajectoryLinePattern { solid, dotted }

/// 궤적 스타일: 색, 굵기, 질감, 꼬리, 선 끝, 효과, 잔상, 지면 페이드, 가장자리, 정점 색, 머리·착지·정점·흐름 효과, 선 모양
/// 원근은 스타일 값이 아닌 상시 규칙 (TrajectoryDepth), 옛 저장본의 depthLevel은 읽지 않음 (#246)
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
    this.streakLevel = TrajectoryEffectLevel.off,
    this.isFadeOutEnabled = false,
    this.headEffect = TrajectoryHeadEffect.none,
    this.isGroundFadeEnabled = true,
    this.hasEdge = false,
    this.peakColor,
    this.landingEffect = TrajectoryLandingEffect.none,
    this.hasApexMarker = false,
    this.isFlowEnabled = false,
    this.linePattern = TrajectoryLinePattern.solid,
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
  static const String _streakLevelKey = 'streakLevel';
  static const String _isFadeOutEnabledKey = 'isFadeOutEnabled';
  // 옛 공 표식 켬·끔: 새 저장본도 머리 효과가 있으면 true로 함께 기록 (옛 앱에서 공으로 보임)
  static const String _hasBallMarkerKey = 'hasBallMarker';
  static const String _headEffectKey = 'headEffect';
  static const String _landingEffectKey = 'landingEffect';
  static const String _hasApexMarkerKey = 'hasApexMarker';
  static const String _isFlowEnabledKey = 'isFlowEnabled';
  static const String _linePatternKey = 'linePattern';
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

  // 속도 잔상: 재생 중 머리 뒤 밝은 구간의 길이와 세기
  final TrajectoryEffectLevel streakLevel;
  final bool isFadeOutEnabled;

  // 머리 효과: 비행 중 머리 위치 (공은 머리가 보이는 동안 항상)
  final TrajectoryHeadEffect headEffect;

  // 지면 페이드: 출발 구간이 경로를 따라 투명 > 불투명 (볼펜·형광펜 질감)
  final bool isGroundFadeEnabled;

  // 가장자리: 저장 형식 하위 호환용으로 읽기만 유지, 그리기에는 쓰지 않음 (#88)
  final bool hasEdge;

  // 높이 기준 2색: null 꺼짐, 값이 있으면 정점 높이 75% 도달 전 color > 이후 peakColor (굵기 일정)
  final Color? peakColor;

  // 착지 효과: 머리가 착지점에 닿은 뒤 한 번
  final TrajectoryLandingEffect landingEffect;

  // 정점 표시: 머리가 정점을 지난 뒤 정점에 반짝임
  final bool hasApexMarker;

  // 흐름: 그려진 선을 따라 빛이 지나감 (착지 뒤 한 바퀴까지)
  final bool isFlowEnabled;
  final TrajectoryLinePattern linePattern;

  bool get hasBallMarker => headEffect == TrajectoryHeadEffect.ball;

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
    TrajectoryEffectLevel? streakLevel,
    bool? isFadeOutEnabled,
    TrajectoryHeadEffect? headEffect,
    bool? isGroundFadeEnabled,
    bool? hasEdge,
    Color? Function()? peakColor,
    TrajectoryLandingEffect? landingEffect,
    bool? hasApexMarker,
    bool? isFlowEnabled,
    TrajectoryLinePattern? linePattern,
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
      streakLevel: streakLevel ?? this.streakLevel,
      isFadeOutEnabled: isFadeOutEnabled ?? this.isFadeOutEnabled,
      headEffect: headEffect ?? this.headEffect,
      isGroundFadeEnabled: isGroundFadeEnabled ?? this.isGroundFadeEnabled,
      hasEdge: hasEdge ?? this.hasEdge,
      peakColor: peakColor == null ? this.peakColor : peakColor(),
      landingEffect: landingEffect ?? this.landingEffect,
      hasApexMarker: hasApexMarker ?? this.hasApexMarker,
      isFlowEnabled: isFlowEnabled ?? this.isFlowEnabled,
      linePattern: linePattern ?? this.linePattern,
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
    _streakLevelKey: streakLevel.name,
    _isFadeOutEnabledKey: isFadeOutEnabled,
    _hasBallMarkerKey: headEffect != TrajectoryHeadEffect.none,
    _headEffectKey: headEffect.name,
    _isGroundFadeEnabledKey: isGroundFadeEnabled,
    _hasEdgeKey: hasEdge,
    _peakColorKey: peakColor?.toARGB32(),
    _landingEffectKey: landingEffect.name,
    _hasApexMarkerKey: hasApexMarker,
    _isFlowEnabledKey: isFlowEnabled,
    _linePatternKey: linePattern.name,
  };

  /// JSON > 스타일 (모르는 enum 이름·빠진 값·형이 다른 값은 fallback 값)
  /// 지면 페이드·가장자리가 없는 옛 저장본: 지면 페이드 켬, 가장자리 끔
  /// 정점 색이 없는 옛 저장본: 2색 꺼짐, 머리 효과가 없는 옛 저장본: 공 표식 켬이면 공
  factory TrajectoryStyle.fromJson(Object? json) {
    if (json is! Map) return fallback;
    final Object? colorValue = json[_colorKey];
    final Object? gradientEndColorValue = json[_gradientEndColorKey];
    final Object? thicknessValue = json[_thicknessKey];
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
      texture: _readEnum(TrajectoryTexture.values, json[_textureKey]),
      tail: _readEnum(TrajectoryTail.values, json[_tailKey]),
      lineEnd: _readEnum(TrajectoryLineEnd.values, json[_lineEndKey]),
      glowLevel: _readEnum(TrajectoryEffectLevel.values, json[_glowLevelKey]),
      shadowLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_shadowLevelKey],
      ),
      streakLevel: _readEnum(
        TrajectoryEffectLevel.values,
        json[_streakLevelKey],
      ),
      isFadeOutEnabled: _isJsonTrue(json[_isFadeOutEnabledKey], false),
      headEffect: _readHeadEffect(json),
      isGroundFadeEnabled: _isJsonTrue(json[_isGroundFadeEnabledKey], true),
      hasEdge: _isJsonTrue(json[_hasEdgeKey], false),
      peakColor: peakColorValue is int ? Color(peakColorValue) : null,
      landingEffect: _readEnum(
        TrajectoryLandingEffect.values,
        json[_landingEffectKey],
      ),
      hasApexMarker: _isJsonTrue(json[_hasApexMarkerKey], false),
      isFlowEnabled: _isJsonTrue(json[_isFlowEnabledKey], false),
      linePattern: _readEnum(
        TrajectoryLinePattern.values,
        json[_linePatternKey],
      ),
    );
  }

  /// 머리 효과: 새 키 우선, 없으면 옛 공 표식 켬·끔 (켬 > 공)
  static TrajectoryHeadEffect _readHeadEffect(Map<Object?, Object?> json) {
    if (json.containsKey(_headEffectKey)) {
      return _readEnum(TrajectoryHeadEffect.values, json[_headEffectKey]);
    }
    return _isJsonTrue(json[_hasBallMarkerKey], false)
        ? TrajectoryHeadEffect.ball
        : TrajectoryHeadEffect.none;
  }

  /// JSON 값이 true인지 (bool이 아니거나 빠지면 isTrueWhenMissing)
  static bool _isJsonTrue(Object? jsonValue, bool isTrueWhenMissing) =>
      jsonValue is bool ? jsonValue : isTrueWhenMissing;

  /// enum 이름 > 값 (모르는 이름은 첫 값 = 기본값)
  static T _readEnum<T extends Enum>(List<T> enumValues, Object? name) {
    for (final T enumValue in enumValues) {
      if (enumValue.name == name) return enumValue;
    }
    return enumValues.first;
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
          other.streakLevel == streakLevel &&
          other.isFadeOutEnabled == isFadeOutEnabled &&
          other.headEffect == headEffect &&
          other.isGroundFadeEnabled == isGroundFadeEnabled &&
          other.hasEdge == hasEdge &&
          other.peakColor == peakColor &&
          other.landingEffect == landingEffect &&
          other.hasApexMarker == hasApexMarker &&
          other.isFlowEnabled == isFlowEnabled &&
          other.linePattern == linePattern;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    color,
    gradientEndColor,
    thickness,
    texture,
    tail,
    lineEnd,
    glowLevel,
    shadowLevel,
    streakLevel,
    isFadeOutEnabled,
    headEffect,
    isGroundFadeEnabled,
    hasEdge,
    peakColor,
    landingEffect,
    hasApexMarker,
    isFlowEnabled,
    linePattern,
  ]);
}
