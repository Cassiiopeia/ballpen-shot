import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 날짜 묶음 머리글: 날짜 + 그날 샷 개수 (작은 회색 글자), 선택 모드면 오른쪽 "전체 선택"·"선택 해제"
class ShotDateGroupHeader extends StatelessWidget {
  const ShotDateGroupHeader({
    super.key,
    required this.dateLabel,
    required this.shotCount,
    this.onToggleSelectionPressed,
    this.isWholeGroupSelected = false,
  });

  final String dateLabel;
  final int shotCount;
  // null: 선택 모드 아님 (오른쪽 버튼 없음)
  final VoidCallback? onToggleSelectionPressed;
  // 그날 샷을 모두 골랐는지 (버튼이 "선택 해제")
  final bool isWholeGroupSelected;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final VoidCallback? onToggleSelectionPressed =
        this.onToggleSelectionPressed;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          // 오른쪽 버튼 자리(touchTarget)가 위아래 여백을 겸함
          top: BsSpacing.xs,
        ),
        // 날짜·개수는 왼쪽, 버튼은 오른쪽 끝 (큰 글자에서 모자라면 버튼이 아래 줄로)
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: BsSpacing.sm,
            children: <Widget>[
              _buildDateLine(texts),
              if (onToggleSelectionPressed != null)
                _buildSelectionToggle(texts, onToggleSelectionPressed),
            ],
          ),
        ),
      ),
    );
  }

  /// 날짜 + 개수 (버튼이 없어도 선택 모드와 같은 높이 유지)
  Widget _buildDateLine(AppLocalizations texts) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: BsSizes.touchTarget),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              KoreanLineBreak.keepWordsWhole(dateLabel),
              semanticsLabel: dateLabel,
              style: BsTypography.sectionTitle,
            ),
          ),
          const SizedBox(width: BsSpacing.sm),
          Text(
            texts.libraryShotCount(shotCount),
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 선택 모드 글자 버튼
  Widget _buildSelectionToggle(
    AppLocalizations texts,
    VoidCallback onToggleSelectionPressed,
  ) {
    return SizedBox(
      height: BsSizes.touchTarget,
      child: BsPillButton(
        label: isWholeGroupSelected
            ? texts.libraryGroupDeselect
            : texts.libraryGroupSelectAll,
        isCompact: true,
        isDense: true,
        isTextOnly: true,
        onPressed: onToggleSelectionPressed,
      ),
    );
  }
}
