import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 설정 목록 한 줄: 아이콘 + 제목 + (값, 켬·끔 표시 또는 화살표) + 오른쪽 버튼, onPressed가 null이면 값만 보여 주는 줄
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.valueText,
    this.isToggledOn,
    this.onPressed,
    this.trailingAction,
  });

  final IconData icon;
  final String title;
  // 오른쪽에 보여 줄 값 (앱 버전 등)
  final String? valueText;
  // 켬·끔 줄의 현재 값 (null이면 켬·끔 줄 아님, 화살표 대신 선택 표시)
  final bool? isToggledOn;
  final VoidCallback? onPressed;
  // 값 오른쪽의 작은 버튼 (권한 꺼짐의 설정 열기 등)
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final String? valueText = this.valueText;
    final bool? isToggledOn = this.isToggledOn;
    final Widget? trailingAction = this.trailingAction;
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.lg,
        vertical: BsSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: BsSizes.icon, color: BsColors.textSecondary),
          const SizedBox(width: BsSpacing.md),
          Expanded(child: Text(title, style: BsTypography.body)),
          if (valueText != null)
            Text(
              valueText,
              style: BsTypography.body.copyWith(color: BsColors.textSecondary),
            ),
          if (trailingAction != null) ...<Widget>[
            const SizedBox(width: BsSpacing.md),
            trailingAction,
          ],
          if (isToggledOn != null)
            BsSelectionMark(isSelected: isToggledOn)
          else if (onPressed != null)
            const Icon(
              Icons.chevron_right_rounded,
              size: BsSizes.icon,
              color: BsColors.textSecondary,
            ),
        ],
      ),
    );
    if (onPressed == null) return row;
    return BsPressable(
      semanticLabel: title,
      isSelected: isToggledOn,
      onPressed: onPressed,
      child: row,
    );
  }
}
