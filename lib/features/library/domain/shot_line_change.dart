import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 여러 샷의 선 바꾸기: 사용자가 누른 항목(모양, 색, 두께, 꼬리)만 담고 나머지는 샷마다 그대로
@immutable
class ShotLineChange {
  const ShotLineChange({
    this.shape,
    this.presetId,
    this.color,
    this.thickness,
    this.tail,
  });

  /// 프리셋 고름: 모양·색·두께·꼬리를 프리셋 값으로 다시 정하므로 앞서 고른 값은 버림
  ShotLineChange.preset(TrajectoryPreset preset)
    : this(shape: preset.style, presetId: preset.id);

  /// 고른 모양 (null: 모양 그대로)
  final TrajectoryStyle? shape;

  /// shape 가 프리셋이면 그 id
  final String? presetId;
  final Color? color;
  final double? thickness;
  final TrajectoryTail? tail;

  bool get isEmpty =>
      shape == null && color == null && thickness == null && tail == null;

  ShotLineChange withColor(Color picked) => _copyWith(color: picked);

  ShotLineChange withThickness(double picked) => _copyWith(thickness: picked);

  ShotLineChange withTail(TrajectoryTail picked) => _copyWith(tail: picked);

  /// 샷의 지금 선 > 바뀐 선 (착지 후 페이드·착지 효과는 샷마다 그대로)
  TrajectoryStyle applyToStyle(TrajectoryStyle current, List<Color> palette) {
    TrajectoryStyle style =
        shape?.copyWith(
          isFadeOutEnabled: current.isFadeOutEnabled,
          landingEffect: current.landingEffect,
        ) ??
        current;
    final Color? pickedColor = color;
    if (pickedColor != null) {
      style = TrajectoryStyleOptions.withColor(style, pickedColor, palette);
    }
    return style.copyWith(thickness: thickness, tail: tail);
  }

  /// 샷 편집 내용에 적용 (선이 바뀌지 않으면 그대로, 직접 고친 선이면 프리셋 선택 해제)
  ShotContent applyTo(ShotContent content, List<Color> palette) {
    final TrajectoryStyle style = applyToStyle(content.style, palette);
    if (style == content.style) return content;
    final bool isPresetOnly =
        color == null && thickness == null && tail == null;
    return content.withStyle(style, isPresetOnly ? presetId : null);
  }

  ShotLineChange _copyWith({
    Color? color,
    double? thickness,
    TrajectoryTail? tail,
  }) => ShotLineChange(
    shape: shape,
    presetId: presetId,
    color: color ?? this.color,
    thickness: thickness ?? this.thickness,
    tail: tail ?? this.tail,
  );
}
