import 'package:flutter/widgets.dart';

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
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          // 오른쪽 버튼 자리(touchTarget)가 위아래 여백을 겸함
          top: BsSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            // 날짜·개수는 남는 폭 전부, 버튼은 오른쪽 끝 (큰 글자에서 모자라면 날짜를 줄임표로)
            Expanded(
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      dateLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BsTypography.sectionTitle,
                    ),
                  ),
                  const SizedBox(width: BsSpacing.sm),
                  Text(
                    texts.libraryShotCount(shotCount),
                    style: BsTypography.caption.copyWith(
                      color: BsColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            _buildSelectionToggle(texts),
          ],
        ),
      ),
    );
  }

  /// 선택 모드에서만: 글자 버튼 (머리글 높이를 바꾸지 않게 선택 모드 밖에서도 같은 높이 유지)
  Widget _buildSelectionToggle(AppLocalizations texts) {
    final VoidCallback? onToggleSelectionPressed =
        this.onToggleSelectionPressed;
    return SizedBox(
      height: BsSizes.touchTarget,
      child: onToggleSelectionPressed == null
          ? null
          : BsPillButton(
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
