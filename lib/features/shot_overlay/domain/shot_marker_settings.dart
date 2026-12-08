import 'package:flutter/foundation.dart';

/// 타깃 모양 6종: none 없음, ring 고리, bullseye 과녁, flag 깃발, pin 핀, cross 십자
enum TargetMarkerShape { none, ring, bullseye, flag, pin, cross }

/// 타깃 라벨 3종: none 없음, target `타깃` 글자, distance 거리(`150m`)
enum TargetMarkerLabel { none, target, distance }

/// 라벨 모양 2종: bubble 말풍선, plain 글자만
enum TargetLabelStyle { bubble, plain }

/// 영상에 고정되는 표식 설정 (샷 단위): 타석 켬, 타깃 모양·라벨·라벨 모양, 크기 %
/// 기본은 모두 꺼짐. 자리·거리는 타구마다 (BallFlight.targetPosition·targetDistance)
@immutable
class ShotMarkerSettings {
  const ShotMarkerSettings({
    this.isTeeVisible = false,
    this.targetShape = TargetMarkerShape.none,
    this.targetLabel = TargetMarkerLabel.none,
    this.targetLabelStyle = TargetLabelStyle.bubble,
    this.sizePercent = defaultSizePercent,
  });

  /// 모두 꺼짐
  static const ShotMarkerSettings hidden = ShotMarkerSettings();

  // 크기 % (기본, 범위, 한 번에 바꾸는 폭)
  static const int defaultSizePercent = 100;
  static const int minimumSizePercent = 50;
  static const int maximumSizePercent = 150;
  static const int sizePercentStep = 25;

  // JSON 키
  static const String _isTeeVisibleKey = 'isTeeVisible';
  static const String _targetShapeKey = 'targetShape';
  static const String _targetLabelKey = 'targetLabel';
  static const String _targetLabelStyleKey = 'targetLabelStyle';
  static const String _sizePercentKey = 'markerSizePercent';

  /// 타석(출발점 발밑 고리) 표시
  final bool isTeeVisible;
  final TargetMarkerShape targetShape;
  final TargetMarkerLabel targetLabel;
  final TargetLabelStyle targetLabelStyle;

  /// 타석·타깃 크기 % (minimumSizePercent..maximumSizePercent)
  final int sizePercent;

  /// 타깃이 보이는지: 모양 또는 라벨 중 하나라도 켬
  bool get isTargetVisible =>
      targetShape != TargetMarkerShape.none ||
      targetLabel != TargetMarkerLabel.none;

  /// 표식이 하나라도 보이는지
  bool get hasVisibleMarker => isTeeVisible || isTargetVisible;

  ShotMarkerSettings copyWith({
    bool? isTeeVisible,
    TargetMarkerShape? targetShape,
    TargetMarkerLabel? targetLabel,
    TargetLabelStyle? targetLabelStyle,
    int? sizePercent,
  }) => ShotMarkerSettings(
    isTeeVisible: isTeeVisible ?? this.isTeeVisible,
    targetShape: targetShape ?? this.targetShape,
    targetLabel: targetLabel ?? this.targetLabel,
    targetLabelStyle: targetLabelStyle ?? this.targetLabelStyle,
    sizePercent: sizePercent == null
        ? this.sizePercent
        : sizePercent.clamp(minimumSizePercent, maximumSizePercent),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    _isTeeVisibleKey: isTeeVisible,
    _targetShapeKey: targetShape.name,
    _targetLabelKey: targetLabel.name,
    _targetLabelStyleKey: targetLabelStyle.name,
    _sizePercentKey: sizePercent,
  };

  /// JSON > 설정 (모르는 이름·형이 다른 값·범위 밖 크기는 기본값 = 꺼짐)
  static ShotMarkerSettings fromJson(Object? json) {
    if (json is! Map) return hidden;
    final Object? sizePercentValue = json[_sizePercentKey];
    return ShotMarkerSettings(
      isTeeVisible: json[_isTeeVisibleKey] == true,
      targetShape: _readEnum(TargetMarkerShape.values, json[_targetShapeKey]),
      targetLabel: _readEnum(TargetMarkerLabel.values, json[_targetLabelKey]),
      targetLabelStyle: _readEnum(
        TargetLabelStyle.values,
        json[_targetLabelStyleKey],
      ),
      sizePercent:
          sizePercentValue is int &&
              sizePercentValue >= minimumSizePercent &&
              sizePercentValue <= maximumSizePercent
          ? sizePercentValue
          : defaultSizePercent,
    );
  }

  /// 이름 > enum (모르면 첫 값 = 꺼짐·기본)
  static T _readEnum<T extends Enum>(List<T> candidates, Object? name) {
    for (final T candidate in candidates) {
      if (candidate.name == name) return candidate;
    }
    return candidates.first;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotMarkerSettings &&
          other.isTeeVisible == isTeeVisible &&
          other.targetShape == targetShape &&
          other.targetLabel == targetLabel &&
          other.targetLabelStyle == targetLabelStyle &&
          other.sizePercent == sizePercent;

  @override
  int get hashCode => Object.hash(
    isTeeVisible,
    targetShape,
    targetLabel,
    targetLabelStyle,
    sizePercent,
  );
}
