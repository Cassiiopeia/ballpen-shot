import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 잉크 색 표: 경로 진행률별 색 단계 만들기, 진행률로 색 고르기
class TrajectoryInkColors {
  const TrajectoryInkColors._();

  // 경로 진행률을 나누는 색 단계 수 (그라데이션)
  static const int _colorStepCount = 64;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _black = Color.from(alpha: 1, red: 0, green: 0, blue: 0);

  /// 경로 진행률(0..1) > 색 표의 해당 단계 색
  static Color pick(List<Color> colors, double pathProgress) =>
      colors[(pathProgress * (colors.length - 1)).round()];

  /// 진행률별 색 표: 스타일 색(단색, 그라데이션)에 흰색 섞기, 단색이면 1단계
  static List<Color> buildSteps(
    TrajectoryStyle style, {
    double whiteMixRatio = 0,
    bool isShadow = false,
  }) {
    final gradientEndColor = isShadow ? null : style.gradientEndColor;
    final stepCount = gradientEndColor == null ? 1 : _colorStepCount;
    return List<Color>.generate(stepCount, (stepIndex) {
      final pathProgress = stepCount == 1 ? 0.0 : stepIndex / (stepCount - 1);
      if (isShadow) {
        return _black;
      }
      return Color.lerp(
        gradientEndColor == null
            ? style.color
            : Color.lerp(style.color, gradientEndColor, pathProgress),
        _white,
        whiteMixRatio,
      )!;
    }, growable: false);
  }
}
