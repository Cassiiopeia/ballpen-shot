import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 세그먼트 한 칸: 화면에 보이는 라벨(아이콘이 있으면 아이콘, 라벨은 음성 안내) + 고르면 반환되는 값
class BsSegmentOption<T> {
  const BsSegmentOption({required this.label, required this.value, this.icon});

  final String label;
  final IconData? icon;
  final T value;
}

/// 옵션 선택 한 줄: 고를 수 있는 값을 모두 보여 주고 누르면 바로 선택
/// 선택 칸은 흰 채움 + 검은 글자, 칸 높이가 누름 영역이고 보이는 바탕과 고른 바탕은 안쪽으로 들임
class BsSegmentedControl<T> extends StatelessWidget {
  const BsSegmentedControl({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    this.isCompact = false,
  });

  // 분석 탭은 보이는 판만 칩 높이로 줄이고 누름 영역은 그대로 유지
  final bool isCompact;
  final List<BsSegmentOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final double trackInset = isCompact
        ? (BsSizes.touchTarget - BsSizes.chipHeight) / 2
        : BsSizes.segmentedTrackInset;
    final int selectedIndex = options.indexWhere(
      (BsSegmentOption<T> option) => option.value == selectedValue,
    );
    return Stack(
      children: <Widget>[
        Positioned.fill(
          top: trackInset,
          bottom: trackInset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: BsColors.raised,
              borderRadius: BorderRadius.circular(BsRadius.pill),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? BsSpacing.xxs : BsSpacing.xs,
          ),
          child: Stack(
            children: <Widget>[
              if (selectedIndex >= 0)
                Positioned.fill(
                  top: trackInset + BsSpacing.xxs,
                  bottom: trackInset + BsSpacing.xxs,
                  child: _buildIndicator(context, selectedIndex),
                ),
              Row(
                children: <Widget>[
                  for (final BsSegmentOption<T> option in options)
                    Expanded(child: _buildSegment(option)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 고른 칸 바탕: 칸 사이를 미끄러지며 이동
  Widget _buildIndicator(BuildContext context, int selectedIndex) {
    return AnimatedAlign(
      duration: BsMotion.resolve(context, BsMotion.tabSlide),
      curve: BsMotion.curve,
      alignment: Alignment(
        options.length == 1 ? 0 : selectedIndex / (options.length - 1) * 2 - 1,
        0,
      ),
      child: FractionallySizedBox(
        widthFactor: 1 / options.length,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: BsColors.accent,
            borderRadius: BorderRadius.circular(BsRadius.pill),
          ),
        ),
      ),
    );
  }

  Widget _buildSegment(BsSegmentOption<T> option) {
    final bool isSelected = option.value == selectedValue;
    return BsPressable(
      semanticLabel: option.label,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: () => onChanged(option.value),
      child: Container(
        height: BsSizes.touchTarget,
        alignment: Alignment.center,
        // 칸 폭이 모자라면 글자를 줄여 옆 칸 글자와 붙지 않게
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? BsSpacing.xxs : BsSpacing.xs,
        ),
        child: _buildSegmentContent(
          option,
          isSelected ? BsColors.onAccent : BsColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildSegmentContent(BsSegmentOption<T> option, Color color) {
    final IconData? icon = option.icon;
    if (icon != null) return Icon(icon, size: BsSizes.iconSmall, color: color);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        option.label,
        maxLines: 1,
        style: (isCompact ? BsTypography.meta : BsTypography.label).copyWith(
          color: color,
        ),
      ),
    );
  }
}
