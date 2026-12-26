import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_lock_mark.dart';
import 'bs_pressable.dart';

/// 칩: 선택 시 흰 채움 + 검은 글자, 아니면 판 색 + 1px 선 + 흐린 글자
class BsFilterChip extends StatelessWidget {
  const BsFilterChip({
    super.key,
    required this.label,
    this.icon,
    required this.isSelected,
    required this.onPressed,
    this.isExpanded = false,
    this.isDense = false,
    this.isLocked = false,
  });

  static const double _horizontalPadding = BsSpacing.md + BsSpacing.xxs;

  final String label;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onPressed;
  // 부모 폭을 가득 채우고 글자는 가운데 (켬·끔 칩을 같은 폭으로 나눌 때)
  final bool isExpanded;
  // 글자 옆 자물쇠 (누르면 구매 안내)
  final bool isLocked;
  // 좌우 여백을 줄임 (칩이 많은 줄을 옆으로 밀지 않고 한눈에)
  final bool isDense;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = isSelected
        ? BsColors.onAccent
        : BsColors.textSecondary;
    return BsPressable(
      semanticLabel: isLocked
          ? '$label, ${AppLocalizations.of(context).commonLocked}'
          : label,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.resolve(context, BsMotion.fast),
        curve: BsMotion.curve,
        // 최소 폭(누름 영역과 같게, 짧은 글자 칩이 시작선에서 밀리지 않게)·최소 높이(큰 글자에서 안 잘리게)
        constraints: const BoxConstraints(
          minWidth: BsSizes.touchTarget,
          minHeight: BsSizes.chipHeight,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: isDense ? BsSpacing.sm : _horizontalPadding,
        ),
        decoration: BoxDecoration(
          color: isSelected ? BsColors.accent : BsColors.card,
          border: Border.all(
            color: isSelected ? BsColors.accent : BsColors.line,
          ),
          borderRadius: BorderRadius.circular(BsRadius.pill),
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              const SizedBox(width: BsSpacing.xs),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: BsTypography.label.copyWith(color: foreground),
                ),
              ),
            ),
            if (isLocked) ...<Widget>[
              const SizedBox(width: BsSpacing.xs),
              const ExcludeSemantics(child: BsLockMark()),
            ],
          ],
        ),
      ),
    );
  }
}
