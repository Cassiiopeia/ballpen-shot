import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 누를 수 있는 영역 공통: 눌림 축소, 최소 터치 크기, Semantics(button, label, selected)
class BsPressable extends StatefulWidget {
  const BsPressable({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
    this.semanticValue,
    this.isSelected,
  });

  final String semanticLabel;
  final String? semanticValue;
  // null: 비활성 (흐리게 표시, 탭 무시)
  final VoidCallback? onPressed;
  // null: 선택 개념 없는 버튼
  final bool? isSelected;
  final Widget child;

  @override
  State<BsPressable> createState() => _BsPressableState();
}

class _BsPressableState extends State<BsPressable> {
  static const double _disabledOpacity = 0.4;

  bool _isPressed = false;

  bool get _isEnabled => widget.onPressed != null;

  void _setPressed(bool isPressed) {
    if (!_isEnabled || _isPressed == isPressed) return;
    setState(() => _isPressed = isPressed);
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
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: BsSizes.touchTarget,
            minHeight: BsSizes.touchTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AnimatedScale(
              scale: _isPressed ? BsMotion.pressedScale : 1,
              duration: BsMotion.fast,
              curve: BsMotion.curve,
              child: AnimatedOpacity(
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
}
