import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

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
  // 선택 모드가 아닐 때 "선택" 앞에 놓는 위젯 (설정 버튼 등)
  final Widget trailing;

  static const String title = '보관함';
  static const String _selectLabel = '선택';
  // 선택 모드 끝내기 (고른 샷은 그대로 두고 나감)
  static const String finishSelectionLabel = '완료';
  static const String _allFilterLabel = '전체';
  static const String selectAllLabel = '모두 선택';
  static const String clearAllLabel = '모두 해제';

  static String formatSelectedCount(int selectedShotCount) =>
      '$selectedShotCount개 선택';

  @override
  Widget build(BuildContext context) {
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
                    title: formatSelectedCount(selectedShotCount),
                    actionLabel: finishSelectionLabel,
                    onActionPressed: onFinishSelectionPressed,
                    leadingAction: Padding(
                      padding: const EdgeInsets.only(right: BsSpacing.sm),
                      child: BsPillButton(
                        label: isAllSelected ? clearAllLabel : selectAllLabel,
                        isCompact: true,
                        isDense: true,
                        onPressed: onSelectAllPressed,
                      ),
                    ),
                  )
                : _buildTitleRow(
                    key: const ValueKey<bool>(false),
                    title: ShotLibraryHeader.title,
                    actionLabel: _selectLabel,
                    onActionPressed: onSelectPressed,
                    leadingAction: trailing,
                  ),
          ),
          const SizedBox(height: BsSpacing.sm),
          Row(
            children: <Widget>[
              BsFilterChip(
                label: _allFilterLabel,
                isSelected: filter == ShotFilter.all,
                onPressed: () => onFilterSelected(ShotFilter.all),
              ),
              const SizedBox(width: BsSpacing.sm),
              BsFilterChip(
                label: BsLabels.favorites,
                icon: Icons.star_rounded,
                isSelected: filter == ShotFilter.favorites,
                onPressed: () => onFilterSelected(ShotFilter.favorites),
              ),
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
    return Row(
      key: key,
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BsTypography.largeTitle,
          ),
        ),
        leadingAction,
        BsPillButton(
          label: actionLabel,
          isCompact: true,
          onPressed: onActionPressed,
        ),
      ],
    );
  }
}
