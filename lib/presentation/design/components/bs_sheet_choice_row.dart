import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';
import 'bs_word_text.dart';

/// 시트 선택 줄: 줄마다 판 하나, 왼쪽 이름 / 오른쪽 값 + 선택 표시. 줄 전체가 누름 영역
/// 줄 사이 간격(BsSpacing.sm)은 쓰는 쪽 목록이 둠
class BsSheetChoiceRow extends StatelessWidget {
  const BsSheetChoiceRow({
    super.key,
    required this.title,
    required this.isSelected,
    required this.trailing,
    required this.onPressed,
    this.valueText,
    this.semanticLabel,
  });

  final String title;
  final String? valueText;
  // null: title 을 읽음
  final String? semanticLabel;
  final bool isSelected;
  // 선택 표시
  final Widget trailing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String? valueText = this.valueText;
    return BsPressable(
      semanticLabel: semanticLabel ?? title,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      pressedScale: BsMotion.surfacePressedScale,
      onPressed: onPressed,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: BsSizes.sheetChoiceRowHeight,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.cardInset,
          vertical: BsSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: BsColors.raised,
          borderRadius: BorderRadius.circular(BsRadius.inner),
        ),
        child: Row(
          children: <Widget>[
            // 큰 글자에서 한 줄에 못 들어가면 값이 이름 아래 줄로
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: BsSpacing.md,
                children: <Widget>[
                  BsWordText(title, style: BsTypography.sectionTitle),
                  if (valueText != null)
                    Text(
                      valueText,
                      style: BsTypography.body.copyWith(
                        color: BsColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: BsSpacing.md),
            trailing,
          ],
        ),
      ),
    );
  }
}
