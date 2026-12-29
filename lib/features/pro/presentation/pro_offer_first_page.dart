import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_ball_stage.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// PRO 안내 첫 화면: 장면 + 이름 + 사는 것 두 줄, 아래 카드의 윗머리가 살짝 보이는 높이
class ProOfferFirstPage extends StatelessWidget {
  const ProOfferFirstPage({
    super.key,
    required this.availableHeight,
    required this.isLargeText,
  });

  // 큰 글자에서 장면이 차지하는 높이 (남는 높이 비율)
  static const double _largeTextSceneFraction = 0.4;

  final double availableHeight;
  final bool isLargeText;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    const Widget scene = ProBallStage();
    final List<Widget> words = <Widget>[
      BsRiseIn(
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: BsSpacing.sm,
          children: <Widget>[
            Text(texts.appName, style: BsTypography.stageTitle),
            const BsProMark(height: BsSizes.proMarkHeight),
          ],
        ),
      ),
      const SizedBox(height: BsSpacing.xs),
      BsRiseIn(
        delay: BsMotion.stageStep,
        child: BsWordText(
          texts.proSettingsOffer(trajectoryPresets.length),
          textAlign: TextAlign.center,
          style: BsTypography.stageBody,
        ),
      ),
      const SizedBox(height: BsSpacing.xxs),
      BsRiseIn(
        delay: BsMotion.stageStep * 2,
        child: BsWordText(
          texts.proSubtitle,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
      ),
      const SizedBox(height: BsSpacing.sm),
    ];
    // 큰 글자에서는 높이를 고정하지 않고 차례로 쌓음
    if (isLargeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: availableHeight * _largeTextSceneFraction,
            child: scene,
          ),
          ...words,
        ],
      );
    }
    return SizedBox(
      height: math.max(
        BsSizes.stageMinimumSceneHeight,
        availableHeight - BsSizes.proPeekHeight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Expanded(child: scene),
          ...words,
        ],
      ),
    );
  }
}
