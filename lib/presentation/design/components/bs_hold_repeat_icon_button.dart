import 'dart:async';

import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import 'bs_icon_button.dart';

/// 바탕 없는 아이콘 버튼: 누르면 한 번, 길게 누르면 떼기 전까지 반복
class BsHoldRepeatIconButton extends StatefulWidget {
  const BsHoldRepeatIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onStep,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onStep;

  @override
  State<BsHoldRepeatIconButton> createState() => _BsHoldRepeatIconButtonState();
}

class _BsHoldRepeatIconButtonState extends State<BsHoldRepeatIconButton> {
  Timer? _repeatTimer;

  void _startRepeating() {
    widget.onStep();
    _repeatTimer?.cancel();
    _repeatTimer = Timer.periodic(
      BsMotion.holdRepeatInterval,
      (_) => widget.onStep(),
    );
  }

  void _stopRepeating() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void dispose() {
    _stopRepeating();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      excludeFromSemantics: true,
      onLongPressStart: (_) => _startRepeating(),
      onLongPressEnd: (_) => _stopRepeating(),
      onLongPressCancel: _stopRepeating,
      child: BsIconButton(
        icon: widget.icon,
        semanticLabel: widget.semanticLabel,
        hasBackground: false,
        onPressed: widget.onStep,
      ),
    );
  }
}
