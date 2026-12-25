import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';
import 'bs_word_text.dart';

/// 목록 줄: [아이콘] 이름/설명 … [값] [오른쪽 위젯 | 꺾쇠]. 줄 전체가 누름 영역
class BsListRow extends StatelessWidget {
  const BsListRow({
    super.key,
    required this.title,
    this.icon,
    this.description,
    this.valueText,
    this.trailing,
    this.onPressed,
    this.isToggledOn,
    this.haptic,
  });

  static const double _maximumValueFraction = 0.45;

  final String title;
  final IconData? icon;
  final String? description;
  final String? valueText;
  // 꺾쇠 대신 놓는 위젯 (토글, 줄 안 버튼)
  final Widget? trailing;
  // null: 값만 보여 주는 줄
  final VoidCallback? onPressed;
  // 켬·끔 줄의 현재 값 (읽기 도구용)
  final bool? isToggledOn;
  final VoidCallback? haptic;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final String? description = this.description;
    final String? valueText = this.valueText;
    final Widget? trailing = this.trailing;
    final Widget row = Container(
      constraints: BoxConstraints(
        minHeight: description == null
            ? BsSizes.listRowMinHeight
            : BsSizes.describedRowMinHeight,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.cardInset,
        vertical: BsSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: BsSizes.rowIcon, color: BsColors.textSecondary),
            const SizedBox(width: BsSpacing.lg),
          ],
          Expanded(child: _buildTexts(title, description)),
          if (valueText != null) ...<Widget>[
            const SizedBox(width: BsSpacing.md),
            // 값은 필요한 폭만, 길면 화면 폭의 절반에서 줄바꿈 (이름이 남는 폭을 씀)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    MediaQuery.sizeOf(context).width * _maximumValueFraction,
              ),
              child: Text(
                valueText,
                textAlign: TextAlign.end,
                style: BsTypography.body.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
            ),
          ],
          if (trailing != null) ...<Widget>[
            const SizedBox(width: BsSpacing.md),
            trailing,
          ] else if (onPressed != null) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            const Icon(
              Icons.chevron_right_rounded,
              size: BsSizes.icon,
              color: BsColors.textMeta,
            ),
          ],
        ],
      ),
    );
    if (onPressed == null) return row;
    return BsPressable(
      semanticLabel: title,
      isSelected: isToggledOn,
      haptic: haptic,
      pressedScale: BsMotion.surfacePressedScale,
      onPressed: onPressed,
      child: row,
    );
  }

  Widget _buildTexts(String title, String? description) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        BsWordText(title, style: BsTypography.sectionTitle),
        if (description != null) ...<Widget>[
          const SizedBox(height: BsSpacing.xs),
          BsWordText(
            description,
            style: BsTypography.body.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ],
    );
  }
}
