import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'bs_pressable.dart';

/// 탭 한 칸: 고르면 반환되는 값 + 아이콘 + 항상 보이는 이름
class BsTabItem<T> {
  const BsTabItem({
    required this.value,
    required this.label,
    required this.icon,
  });

  final T value;
  final String label;
  final IconData icon;
}

/// 아래 탭 줄: 아이콘 위 이름 아래, 선택 탭은 위쪽 가는 흰 선(+ 약한 glow)이 미끄러지듯 이동 (선택 없음 null > 선 숨김)
class BsTabBar<T> extends StatelessWidget {
  const BsTabBar({
    super.key,
    required this.tabs,
    required this.selectedValue,
    required this.onChanged,
  });

  // 표시 선이 칸 폭에서 양쪽으로 비우는 비율
  static const double _indicatorInsetFraction = 0.22;

  final List<BsTabItem<T>> tabs;
  final T? selectedValue;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final int selectedIndex = tabs.indexWhere(
      (BsTabItem<T> tab) => tab.value == selectedValue,
    );
    return SizedBox(
      height: BsSizes.tabBarHeight,
      child: Stack(
        children: <Widget>[
          _buildTabRow(),
          if (selectedIndex >= 0)
            Positioned.fill(child: _buildIndicator(context, selectedIndex)),
        ],
      ),
    );
  }

  /// 탭 줄: 균등 칸, 이름 글자 크기는 가장 긴 이름에 맞춘 하나
  Widget _buildTabRow() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double labelScale = BsLabelFit.toSharedScale(<double>[
          for (final BsTabItem<T> tab in tabs)
            BsLabelFit.measureWidth(context, tab.label, BsTypography.caption),
        ], constraints.maxWidth / tabs.length - BsSpacing.xs * 2);
        return Row(
          children: <Widget>[
            for (final BsTabItem<T> tab in tabs)
              Expanded(child: _buildTab(tab, labelScale)),
          ],
        );
      },
    );
  }

  Widget _buildTab(BsTabItem<T> tab, double labelScale) {
    final bool isSelected = tab.value == selectedValue;
    final Color foreground = isSelected
        ? BsColors.textPrimary
        : BsColors.textSecondary;
    return BsPressable(
      semanticLabel: tab.label,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: () => onChanged(tab.value),
      child: SizedBox(
        width: double.infinity,
        height: BsSizes.tabBarHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(tab.icon, size: BsSizes.iconSmall, color: foreground),
            const SizedBox(height: BsSpacing.xxs),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  style: BsLabelFit.scaleStyle(
                    BsTypography.caption,
                    labelScale,
                  ).copyWith(color: foreground),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 위쪽 가는 흰 선: 선택 칸 위로 0.28초 곡선 이동
  Widget _buildIndicator(BuildContext context, int selectedIndex) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double cellWidth = constraints.maxWidth / tabs.length;
        final double inset = cellWidth * _indicatorInsetFraction;
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: selectedIndex.toDouble()),
          duration: BsMotion.resolve(context, BsMotion.tabSlide),
          curve: BsMotion.curve,
          builder: (BuildContext context, double slidingIndex, Widget? _) {
            return Stack(
              children: <Widget>[
                Positioned(
                  left: cellWidth * slidingIndex + inset,
                  width: cellWidth - inset * 2,
                  top: 0,
                  height: BsSizes.tabIndicatorHeight,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: BsColors.accent,
                      boxShadow: BsGlow.tabIndicator,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
