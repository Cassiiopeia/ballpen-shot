import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 누를 수 있는 영역 공통: 눌림 축소 > 튕기며 복귀, 햅틱, 최소 터치 크기, Semantics(button, label, selected)
/// 시스템 '동작 줄이기'면 크기 대신 불투명도로 눌림 표시
class BsPressable extends StatefulWidget {
  const BsPressable({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
    this.semanticValue,
    this.isSelected,
    this.haptic,
    this.pressedScale = BsMotion.pressedScale,
    this.minimumWidth = BsSizes.touchTarget,
  });

  final String semanticLabel;
  final String? semanticValue;
  // null: 비활성 (흐리게 표시, 탭 무시)
  final VoidCallback? onPressed;
  // null: 선택 개념 없는 버튼
  final bool? isSelected;
  // 누를 때 촉감 (BsHaptics 함수), null이면 없음
  final VoidCallback? haptic;
  // 눌림 배율: 버튼 pressedScale, 판·줄 surfacePressedScale
  final double pressedScale;
  // 누름 영역 최소 폭 (한 줄에 다 놓아야 하는 좁은 칸만 줄임, 높이는 항상 touchTarget)
  final double minimumWidth;
  final Widget child;

  @override
  State<BsPressable> createState() => _BsPressableState();
}

class _BsPressableState extends State<BsPressable>
    with SingleTickerProviderStateMixin {
  static const double _disabledOpacity = 0.4;

  // 0 원래 크기, 1 눌림. 복귀 곡선은 0 아래로 살짝 넘쳐 튕김
  late final AnimationController _pressController = AnimationController(
    vsync: this,
    duration: BsMotion.pressDown,
    reverseDuration: BsMotion.pressRelease,
  );
  late final Animation<double> _pressDepth = CurvedAnimation(
    parent: _pressController,
    curve: Curves.easeOut,
    reverseCurve: BsMotion.spring.flipped,
  );

  bool get _isEnabled => widget.onPressed != null;

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _press() {
    if (_isEnabled) _pressController.forward();
  }

  /// 짧게 눌러도 보이게 다 줄어든 뒤 복귀
  void _release() {
    if (!_isEnabled) return;
    _pressController.forward().then((_) {
      if (mounted) _pressController.reverse();
    });
  }

  void _onTap() {
    widget.haptic?.call();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: _isEnabled,
      selected: widget.isSelected,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      onTap: _isEnabled ? _onTap : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(),
        onTapUp: (_) => _release(),
        onTapCancel: _release,
        onTap: _isEnabled ? _onTap : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.minimumWidth,
            minHeight: BsSizes.touchTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: _buildPressEffect(
              context,
              AnimatedOpacity(
                opacity: _isEnabled ? 1 : _disabledOpacity,
                duration: BsMotion.fast,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPressEffect(BuildContext context, Widget child) {
    final bool isMotionReduced = BsMotion.isReduced(context);
    return AnimatedBuilder(
      animation: _pressDepth,
      child: child,
      builder: (BuildContext context, Widget? child) {
        if (isMotionReduced) {
          return Opacity(
            opacity: _pressController.isDismissed
                ? 1
                : BsMotion.reducedMotionPressedOpacity,
            child: child,
          );
        }
        return Transform.scale(
          scale: 1 - (1 - widget.pressedScale) * _pressDepth.value,
          child: child,
        );
      },
    );
  }
}
