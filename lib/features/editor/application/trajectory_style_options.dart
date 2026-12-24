import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 옵션 띠 선택지: 순환 순서, 표시 이름, 색 변경 규칙
abstract final class TrajectoryStyleOptions {
  // 두께 3단계: 가늘게 3, 보통 5, 굵게 9
  static const List<double> thicknessSteps = <double>[3, 5, 9];
  static const List<String> _thicknessLabels = <String>['가늘게', '보통', '굵게'];

  static const String onLabel = '켬';
  static const String offLabel = '끔';

  // 페이드 아웃 켬: 착지 후 잠시 뒤 사라짐
  static const String fadeOutEnabledLabel = '착지 후';

  /// 두께 > 가장 가까운 단계 값 (세그먼트 선택 표시용)
  static double toNearestThicknessStep(double thickness) =>
      thicknessSteps[_nearestThicknessStepIndex(thickness)];

  /// 두께 > 가장 가까운 단계 이름
  static String toThicknessLabel(double thickness) {
    return _thicknessLabels[_nearestThicknessStepIndex(thickness)];
  }

  static String toTailLabel(TrajectoryTail tail) => switch (tail) {
    TrajectoryTail.full => '전체',
    TrajectoryTail.long => '길게',
    TrajectoryTail.short => '짧게',
  };

  static String toLineEndLabel(TrajectoryLineEnd lineEnd) => switch (lineEnd) {
    TrajectoryLineEnd.round => '둥글게',
    TrajectoryLineEnd.tapered => '뾰족하게',
  };

  static String toEffectLevelLabel(TrajectoryEffectLevel level) {
    return switch (level) {
      TrajectoryEffectLevel.off => offLabel,
      TrajectoryEffectLevel.soft => '약하게',
      TrajectoryEffectLevel.strong => '강하게',
    };
  }

  static String toHeadEffectLabel(TrajectoryHeadEffect effect) =>
      switch (effect) {
        TrajectoryHeadEffect.none => offLabel,
        TrajectoryHeadEffect.ball => '공',
        TrajectoryHeadEffect.flare => '빛',
        TrajectoryHeadEffect.sparks => '불꽃',
      };

  static String toLandingEffectLabel(TrajectoryLandingEffect effect) =>
      switch (effect) {
        TrajectoryLandingEffect.none => offLabel,
        TrajectoryLandingEffect.marker => '자리 표시',
        TrajectoryLandingEffect.ripple => '파동',
        TrajectoryLandingEffect.burst => '터짐',
      };

  static String toLinePatternLabel(TrajectoryLinePattern pattern) =>
      switch (pattern) {
        TrajectoryLinePattern.solid => '실선',
        TrajectoryLinePattern.dotted => '점선',
      };

  /// 켬·끔 > 값 문구 (enabledLabel: 켬 대신 쓸 문구)
  static String toToggleLabel(
    bool isEnabled, {
    String enabledLabel = onLabel,
  }) => isEnabled ? enabledLabel : offLabel;

  /// 배속 > 표시 문구 (0.25 > 0.25x, 1.0 > 1x)
  static String toPlaybackSpeedLabel(double speed) {
    final bool isWholeNumber = speed == speed.roundToDouble();
    return '${isWholeNumber ? speed.round() : speed}x';
  }

  /// 색 변경: 그라데이션이 켜져 있으면 끝 색도 새 색 기준으로 갱신, 2색(정점 색)은 해제
  static TrajectoryStyle withColor(
    TrajectoryStyle style,
    Color color,
    List<Color> palette,
  ) {
    final bool hasGradient = style.gradientEndColor != null;
    return style.copyWith(
      color: color,
      gradientEndColor: hasGradient
          ? () => _gradientEndColorFor(color, palette)
          : null,
      peakColor: () => null,
    );
  }

  /// 그라데이션 켜기(끝 색 = 팔레트의 다음 색) <-> 끄기(단색)
  static TrajectoryStyle withGradientToggled(
    TrajectoryStyle style,
    List<Color> palette,
  ) {
    final bool hasGradient = style.gradientEndColor != null;
    return style.copyWith(
      gradientEndColor: () =>
          hasGradient ? null : _gradientEndColorFor(style.color, palette),
    );
  }

  static Color _gradientEndColorFor(Color color, List<Color> palette) {
    // 팔레트 밖 색(프리셋 색)은 첫 색으로 이어짐
    return palette[(palette.indexOf(color) + 1) % palette.length];
  }

  static int _nearestThicknessStepIndex(double thickness) {
    int nearestStepIndex = 0;
    for (int stepIndex = 1; stepIndex < thicknessSteps.length; stepIndex++) {
      final double distance = (thicknessSteps[stepIndex] - thickness).abs();
      final double nearestDistance =
          (thicknessSteps[nearestStepIndex] - thickness).abs();
      if (distance < nearestDistance) nearestStepIndex = stepIndex;
    }
    return nearestStepIndex;
  }
}
