import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_texts.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 스코어 모양 카드 줄: 지금 입력값을 그 모양으로 그린 미리보기 (칸이 비면 칸 이름으로)
class ScorecardStyleCardRow extends StatelessWidget {
  const ScorecardStyleCardRow({
    super.key,
    required this.scorecard,
    required this.onSelected,
  });

  final ShotScorecard scorecard;
  final ValueChanged<ScorecardStyle> onSelected;

  // 카드가 작아 모양마다 읽히는 크기로 그림 (영상 폭 390 기준 배율)
  static const Map<ScorecardStyle, double> _previewScales =
      <ScorecardStyle, double>{
        ScorecardStyle.band: 0.6,
        ScorecardStyle.card: 0.5,
        ScorecardStyle.board: 0.4,
      };

  @override
  Widget build(BuildContext context) {
    final ShotScorecard preview = scorecard.hasContent
        ? scorecard
        : scorecard.copyWith(
            playerName: ShotScorecardTexts.playerName,
            hole: () => 1,
            par: () => ShotScorecard.parChoices[1],
          );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: BsSpacing.sm,
      children: <Widget>[
        for (final ScorecardStyle style in ScorecardStyle.values)
          BsPreviewCard(
            label: ShotScorecardTexts.toStyleLabel(style),
            isSelected: style == scorecard.style,
            onPressed: () => onSelected(style),
            preview: Padding(
              // 아래 모양 이름과 겹치지 않게
              padding: const EdgeInsets.only(bottom: BsSpacing.xl),
              child: ClipRect(
                child: CustomPaint(
                  painter: ShotScorecardPainter(
                    scorecard: preview.copyWith(style: style),
                    window: const OverlayFadeWindow(),
                    readPosition: () => Duration.zero,
                    isMirrored: false,
                    fixedScale: _previewScales[style],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
