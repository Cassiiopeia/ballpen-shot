import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_free_note.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_option_labels.dart';

/// 스코어 모양 카드 줄: 지금 입력값을 그 모양으로 그린 미리보기 (칸이 비면 칸 이름으로)
class ScorecardStyleCardRow extends StatelessWidget {
  const ScorecardStyleCardRow({
    super.key,
    required this.scorecard,
    required this.onSelected,
    this.hasAllStyles = true,
    this.onLockedPressed,
  });

  final ShotScorecard scorecard;
  final ValueChanged<ScorecardStyle> onSelected;
  // false: 첫 모양 외에는 자물쇠 (이미 고른 모양은 그대로 선택 표시)
  final bool hasAllStyles;
  final VoidCallback? onLockedPressed;

  // 카드가 작아 모양마다 읽히는 크기로 그림 (영상 폭 390 기준 배율)
  static const Map<ScorecardStyle, double> _previewScales =
      <ScorecardStyle, double>{
        ScorecardStyle.band: 0.6,
        ScorecardStyle.card: 0.5,
        ScorecardStyle.board: 0.4,
      };

  bool _isLocked(ScorecardStyle style) =>
      !hasAllStyles && style != ScorecardStyle.values.first;

  @override
  Widget build(BuildContext context) {
    final ShotScorecard preview = scorecard.hasContent
        ? scorecard
        : scorecard.copyWith(
            playerName: AppLocalizations.of(context).videoPlayerName,
            hole: () => 1,
            par: () => ShotScorecard.parChoices[1],
          );
    final Widget cards = Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: BsSpacing.sm,
      children: <Widget>[
        for (final ScorecardStyle style in ScorecardStyle.values)
          BsPreviewCard(
            label: ShotOptionLabels.toStyleLabel(
              AppLocalizations.of(context),
              style,
            ),
            isSelected: style == scorecard.style,
            isLocked: _isLocked(style),
            onPressed: () =>
                _isLocked(style) ? onLockedPressed?.call() : onSelected(style),
            preview: ClipRect(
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
      ],
    );
    if (hasAllStyles) return cards;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        BsFreeNote(
          ShotOptionLabels.toStyleLabel(
            AppLocalizations.of(context),
            ScorecardStyle.values.first,
          ),
        ),
        const SizedBox(height: BsSpacing.xs),
        cards,
      ],
    );
  }
}
