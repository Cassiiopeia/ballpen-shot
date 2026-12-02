import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 세그먼트 한 칸: 화면에 보이는 라벨 + 고르면 반환되는 값
class BsSegmentOption<T> {
  const BsSegmentOption({required this.label, required this.value});

  final String label;
  final T value;
}

/// 옵션 선택 한 줄: 고를 수 있는 값을 모두 보여 주고 누르면 바로 선택
/// 선택 칸은 흰 글자 + 1px 흰 고리 + 약한 glow (꽉 찬 흰 타일 없음)
class BsSegmentedControl<T> extends StatelessWidget {
  const BsSegmentedControl({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
  });

  final List<BsSegmentOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BsSpacing.xxs),
      decoration: BoxDecoration(
        color: BsColors.surfaceRaised,
        borderRadius: BorderRadius.circular(BsRadius.md),
        border: Border.all(
          color: BsColors.separatorLine,
          width: BsSizes.borderWidth,
        ),
      ),
      child: Row(
        children: <Widget>[
          for (final BsSegmentOption<T> option in options)
            Expanded(child: _buildSegment(option)),
        ],
      ),
    );
  }

  Widget _buildSegment(BsSegmentOption<T> option) {
    final bool isSelected = option.value == selectedValue;
    return BsPressable(
      semanticLabel: option.label,
      isSelected: isSelected,
      onPressed: () => onChanged(option.value),
      child: AnimatedContainer(
        duration: BsMotion.normal,
        curve: BsMotion.curve,
        height: BsSizes.touchTarget - BsSpacing.sm,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(BsRadius.sm),
          border: Border.all(
            color: isSelected
                ? BsColors.selectionRingSoft
                : BsColors.transparent,
            width: BsSizes.borderWidth,
          ),
          boxShadow: isSelected ? BsGlow.segment : const <BoxShadow>[],
        ),
        child: AnimatedDefaultTextStyle(
          duration: BsMotion.normal,
          curve: BsMotion.curve,
          style: BsTypography.label.copyWith(
            color: isSelected ? BsColors.textPrimary : BsColors.textSecondary,
          ),
          child: Text(option.label, maxLines: 1),
        ),
      ),
    );
  }
}
