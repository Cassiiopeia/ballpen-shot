import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_style_panels.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 첫 실행 선 고르기 판의 문구: 번역 > 판이 받는 글 묶음
abstract final class IntroLineTexts {
  static TrajectoryStylePanelTexts of(AppLocalizations texts) =>
      TrajectoryStylePanelTexts(
        presetTitle: texts.lineStylePresetTitle,
        colorTitle: texts.lineStyleColorTitle,
        thicknessTitle: texts.lineStyleThicknessTitle,
        tailTitle: texts.lineStyleTailTitle,
        fadeTitle: texts.lineStyleFadeTitle,
        fadeDescription: texts.lineStyleFadeDescription,
        moreTitle: texts.lineStyleMoreTitle,
        thicknessLabels: <String>[
          texts.lineThicknessThin,
          texts.lineThicknessMedium,
          texts.lineThicknessThick,
        ],
        tailLabels: <String>[
          texts.lineTailFull,
          texts.lineTailLong,
          texts.lineTailShort,
        ],
        toPresetName: (preset) => texts.linePresetName(preset.id, preset.name),
      );
}
