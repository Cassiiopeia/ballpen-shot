import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함 머리 줄: 제목 + "선택" (선택 모드에서는 고른 개수 + "모두 선택" + "완료"), 아래 거르기 칩
class ShotLibraryHeader extends StatelessWidget {
  const ShotLibraryHeader({
    super.key,
    required this.filter,
    required this.onFilterSelected,
    required this.isSelecting,
    required this.selectedShotCount,
    required this.onSelectPressed,
    required this.onFinishSelectionPressed,
    required this.onSelectAllPressed,
    this.isAllSelected = false,
    this.trailing = const SizedBox.shrink(),
    this.filterTrailing = const SizedBox.shrink(),
  });

  final ShotFilter filter;
  final ValueChanged<ShotFilter> onFilterSelected;
  final bool isSelecting;
  final int selectedShotCount;
  final VoidCallback onSelectPressed;
  final VoidCallback onFinishSelectionPressed;
  // 지금 거른 샷 전체를 고르거나 풂
  final VoidCallback onSelectAllPressed;
  final bool isAllSelected;
  // 선택 모드가 아닐 때 필터 줄 오른쪽 끝에 놓는 위젯 (남은 분석 표시)
  final Widget filterTrailing;
  // 선택 모드가 아닐 때 "선택" 앞에 놓는 위젯 (설정 버튼 등)
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        left: BsSpacing.screenEdge,
        right: BsSpacing.screenEdge,
        top: BsSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AnimatedSwitcher(
            duration: BsMotion.normal,
            switchInCurve: BsMotion.curve,
            switchOutCurve: BsMotion.curve,
            child: isSelecting
                ? _buildTitleRow(
                    key: const ValueKey<bool>(true),
                    title: texts.librarySelectedCount(selectedShotCount),
                    actionLabel: texts.libraryFinishSelection,
                    onActionPressed: onFinishSelectionPressed,
                    leadingAction: Padding(
                      padding: const EdgeInsets.only(right: BsSpacing.sm),
                      child: BsPillButton(
                        label: isAllSelected
                            ? texts.libraryClearAll
                            : texts.librarySelectAll,
                        isCompact: true,
                        isDense: true,
                        onPressed: onSelectAllPressed,
                      ),
                    ),
                  )
                : _buildTitleRow(
                    key: const ValueKey<bool>(false),
                    title: texts.libraryTitle,
                    actionLabel: texts.librarySelect,
                    onActionPressed: onSelectPressed,
                    leadingAction: trailing,
                  ),
          ),
          const SizedBox(height: BsSpacing.sm),
          // 긴 언어·큰 글자에서 칩이 넘치면 다음 줄로, 오른쪽 끝은 남은 분석 표시
          Row(
            // 필터가 두 줄이 되어도 표시는 첫 줄 높이
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: BsSpacing.sm,
                  runSpacing: BsSpacing.sm,
                  children: <Widget>[
                    BsFilterChip(
                      label: texts.libraryFilterAll,
                      isSelected: filter == ShotFilter.all,
                      onPressed: () => onFilterSelected(ShotFilter.all),
                    ),
                    BsFilterChip(
                      label: texts.commonFavorites,
                      icon: Icons.star_rounded,
                      isSelected: filter == ShotFilter.favorites,
                      onPressed: () => onFilterSelected(ShotFilter.favorites),
                    ),
                  ],
                ),
              ),
              if (!isSelecting) filterTrailing,
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTitleRow({
    required Key key,
    required String title,
    required String actionLabel,
    required VoidCallback onActionPressed,
    Widget leadingAction = const SizedBox.shrink(),
  }) {
    // 큰 글자에서 한 줄에 못 들어가면 버튼이 제목 아래 줄로 (제목은 자르지 않음)
    return SizedBox(
      key: key,
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: BsSpacing.sm,
        runSpacing: BsSpacing.sm,
        children: <Widget>[
          Text(
            KoreanLineBreak.keepWordsWhole(title),
            semanticsLabel: title,
            style: BsTypography.largeTitle,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              leadingAction,
              BsPillButton(
                label: actionLabel,
                isCompact: true,
                onPressed: onActionPressed,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
