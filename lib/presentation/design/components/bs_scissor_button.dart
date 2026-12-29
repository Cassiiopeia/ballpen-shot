import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 자르기 가위 버튼: 원형 버튼 상태 셋 (전체: 어두운 원, 자동: 노란 바탕, 직접: 노란 테두리)
/// 자른 상태면 아래에 상태 알약, 자동이 켜지는 순간 가위가 한 번 오므렸다 펴짐
class BsScissorButton extends StatefulWidget {
  const BsScissorButton({
    super.key,
    required this.semanticLabel,
    required this.stateLabel,
    required this.isFilled,
    required this.onPressed,
  });

  // null: 자르지 않음 (알약 없음)
  final String? stateLabel;
  // true: 노란 바탕 (stateLabel만 있고 false면 노란 테두리)
  final bool isFilled;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  State<BsScissorButton> createState() => _BsScissorButtonState();
}

class _BsScissorButtonState extends State<BsScissorButton>
    with SingleTickerProviderStateMixin {
  // 알약이 원 아래로 걸치는 높이
  static const double _labelOverlap = 11;
  // 가위날이 가장 오므라든 세로 배율
  static const double _closedBladeScale = 0.45;

  late final AnimationController _snipController = AnimationController(
    vsync: this,
    duration: BsMotion.iconSnip,
  );
  late final Animation<double> _bladeScale =
      TweenSequence<double>(<TweenSequenceItem<double>>[
        TweenSequenceItem<double>(
          tween: Tween<double>(begin: 1, end: _closedBladeScale),
          weight: 1,
        ),
        TweenSequenceItem<double>(
          tween: Tween<double>(begin: _closedBladeScale, end: 1),
          weight: 1,
        ),
      ]).animate(_snipController);

  @override
  void didUpdateWidget(BsScissorButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFilled &&
        !oldWidget.isFilled &&
        !BsMotion.isReduced(context)) {
      _snipController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _snipController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? stateLabel = widget.stateLabel;
    final bool isFilled = widget.isFilled;
    final bool isTrimmed = stateLabel != null;
    final Duration duration = BsMotion.resolve(context, BsMotion.normal);
    return BsPressable(
      semanticLabel: widget.semanticLabel,
      semanticValue: stateLabel,
      isSelected: isTrimmed,
      onPressed: widget.onPressed,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedContainer(
            duration: duration,
            width: BsSizes.iconButton,
            height: BsSizes.iconButton,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isFilled ? BsColors.filmRange : BsColors.card,
              border: Border.all(
                color: isTrimmed ? BsColors.filmRange : BsColors.separatorLine,
              ),
            ),
            child: AnimatedBuilder(
              animation: _bladeScale,
              builder: (BuildContext context, Widget? child) =>
                  Transform.scale(scaleY: _bladeScale.value, child: child),
              child: Icon(
                Icons.content_cut_rounded,
                size: BsSizes.icon,
                color: isFilled
                    ? BsColors.background
                    : isTrimmed
                    ? BsColors.filmRange
                    : BsColors.textPrimary,
              ),
            ),
          ),
          Positioned(
            bottom: -_labelOverlap,
            child: AnimatedScale(
              scale: isTrimmed ? 1 : 0,
              duration: duration,
              curve: BsMotion.spring,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  color: BsColors.textPrimary,
                  shape: StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
                  child: Text(
                    stateLabel ?? '',
                    // 버튼 크기에 묶인 표시: 큰 글자에서도 가위를 덮지 않음 (읽어 주기는 semanticValue)
                    textScaler: TextScaler.noScaling,
                    style: BsTypography.meta.copyWith(
                      color: BsColors.background,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
