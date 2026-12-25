import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'bs_pressable.dart';
import 'bs_segmented_control.dart';

/// 단계 슬라이더: 두꺼운 알약 트랙 + 큰 흰 손잡이 + 아래 단계 이름 (고른 것만 진하게)
/// 트랙 누르기·끌기와 이름 누르기 모두 선택. selectedValue 가 목록에 없으면 손잡이 없음
class BsStepSlider<T> extends StatelessWidget {
  const BsStepSlider({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
  });

  final List<BsSegmentOption<T>> options;
  final T? selectedValue;
  final ValueChanged<T> onChanged;

  int get _selectedIndex => options.indexWhere(
    (BsSegmentOption<T> option) => option.value == selectedValue,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 읽기 도구는 아래 이름 버튼을 씀
        ExcludeSemantics(child: _buildTrack()),
        const SizedBox(height: BsSpacing.xs),
        _buildLabels(),
      ],
    );
  }

  /// 단계 이름 줄: 균등 칸, 글자 크기는 가장 긴 이름에 맞춘 하나
  Widget _buildLabels() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double labelScale = BsLabelFit.toSharedScale(<double>[
          for (final BsSegmentOption<T> option in options)
            BsLabelFit.measureWidth(context, option.label, BsTypography.label),
        ], constraints.maxWidth / options.length - BsSpacing.xs * 2);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final BsSegmentOption<T> option in options)
              Expanded(child: _buildLabel(option, labelScale)),
          ],
        );
      },
    );
  }

  Widget _buildTrack() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double stepWidth = constraints.maxWidth / options.length;
        void selectAt(Offset localPosition) {
          final int index = (localPosition.dx / stepWidth).floor().clamp(
            0,
            options.length - 1,
          );
          if (index == _selectedIndex) return;
          BsHaptics.selection();
          onChanged(options[index].value);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (TapUpDetails details) => selectAt(details.localPosition),
          onHorizontalDragUpdate: (DragUpdateDetails details) =>
              selectAt(details.localPosition),
          child: Container(
            // 폭을 고정하지 않으면 채움 폭만큼 줄어듦
            width: constraints.maxWidth,
            height: BsSizes.stepSliderHeight,
            decoration: BoxDecoration(
              color: BsColors.raised,
              borderRadius: BorderRadius.circular(BsRadius.pill),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[
                _buildFill(context, stepWidth),
                for (int index = 0; index < options.length; index++)
                  Positioned(
                    left: stepWidth * (index + 0.5) - BsSizes.stepSliderDot / 2,
                    child: const _Dot(),
                  ),
                if (_selectedIndex >= 0) _buildThumb(context, stepWidth),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 처음부터 손잡이까지 채움
  Widget _buildFill(BuildContext context, double stepWidth) {
    final double width = _selectedIndex < 0
        ? 0
        : stepWidth * (_selectedIndex + 0.5) + BsSizes.stepSliderHeight / 2;
    return AnimatedContainer(
      duration: BsMotion.resolve(context, BsMotion.tabSlide),
      curve: BsMotion.curve,
      width: width,
      height: BsSizes.stepSliderHeight,
      decoration: BoxDecoration(
        color: BsColors.trackInactive,
        borderRadius: BorderRadius.circular(BsRadius.pill),
      ),
    );
  }

  Widget _buildThumb(BuildContext context, double stepWidth) {
    return AnimatedPositioned(
      duration: BsMotion.resolve(context, BsMotion.tabSlide),
      curve: BsMotion.curve,
      left: stepWidth * (_selectedIndex + 0.5) - BsSizes.stepSliderThumb / 2,
      child: Container(
        width: BsSizes.stepSliderThumb,
        height: BsSizes.stepSliderThumb,
        decoration: const BoxDecoration(
          color: BsColors.accent,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _buildLabel(BsSegmentOption<T> option, double labelScale) {
    final bool isSelected = option.value == selectedValue;
    return BsPressable(
      semanticLabel: option.label,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: () => onChanged(option.value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            option.label,
            maxLines: 1,
            style: BsLabelFit.scaleStyle(BsTypography.label, labelScale)
                .copyWith(
                  color: isSelected ? BsColors.textPrimary : BsColors.textMeta,
                ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: BsSizes.stepSliderDot,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.dotDim,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
