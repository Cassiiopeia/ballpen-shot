import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 옵션 값 > 화면 언어의 선택지 이름
abstract final class TrajectoryOptionLabels {
  /// 두께 > 가장 가까운 단계 이름
  static String toThicknessLabel(AppLocalizations texts, double thickness) {
    final List<String> labels = <String>[
      texts.lineThicknessThin,
      texts.lineThicknessMedium,
      texts.lineThicknessThick,
    ];
    return labels[TrajectoryStyleOptions.thicknessSteps.indexOf(
      TrajectoryStyleOptions.toNearestThicknessStep(thickness),
    )];
  }

  static String toTailLabel(AppLocalizations texts, TrajectoryTail tail) =>
      switch (tail) {
        TrajectoryTail.full => texts.lineTailFull,
        TrajectoryTail.long => texts.lineTailLong,
        TrajectoryTail.short => texts.lineTailShort,
      };

  static String toLineEndLabel(
    AppLocalizations texts,
    TrajectoryLineEnd lineEnd,
  ) => switch (lineEnd) {
    TrajectoryLineEnd.round => texts.editorLineEndRound,
    TrajectoryLineEnd.tapered => texts.editorLineEndTapered,
  };

  static String toEffectLevelLabel(
    AppLocalizations texts,
    TrajectoryEffectLevel level,
  ) => switch (level) {
    TrajectoryEffectLevel.off => texts.commonOff,
    TrajectoryEffectLevel.soft => texts.editorEffectSoft,
    TrajectoryEffectLevel.strong => texts.editorEffectStrong,
  };

  static String toHeadEffectLabel(
    AppLocalizations texts,
    TrajectoryHeadEffect effect,
  ) => switch (effect) {
    TrajectoryHeadEffect.none => texts.commonOff,
    TrajectoryHeadEffect.ball => texts.editorHeadBall,
    TrajectoryHeadEffect.flare => texts.editorHeadFlare,
    TrajectoryHeadEffect.sparks => texts.editorHeadSparks,
  };

  static String toLandingEffectLabel(
    AppLocalizations texts,
    TrajectoryLandingEffect effect,
  ) => switch (effect) {
    TrajectoryLandingEffect.none => texts.commonOff,
    TrajectoryLandingEffect.marker => texts.editorLandingMarker,
    TrajectoryLandingEffect.ripple => texts.editorLandingRipple,
    TrajectoryLandingEffect.burst => texts.editorLandingBurst,
  };

  static String toLinePatternLabel(
    AppLocalizations texts,
    TrajectoryLinePattern pattern,
  ) => switch (pattern) {
    TrajectoryLinePattern.solid => texts.editorPatternSolid,
    TrajectoryLinePattern.dotted => texts.editorPatternDotted,
  };
}
