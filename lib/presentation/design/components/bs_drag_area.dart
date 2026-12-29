import 'package:flutter/widgets.dart';

import '../tokens/bs_haptics.dart';

/// 영상 위 보이지 않는 끌기 영역: 잡는 순간 햅틱, 끄는 동안의 상태는 부르는 쪽이 가짐
class BsDragArea extends StatelessWidget {
  const BsDragArea({
    super.key,
    required this.semanticLabel,
    required this.onDragStarted,
    required this.onDragged,
    required this.onDragEnded,
  });

  final String semanticLabel;
  final VoidCallback onDragStarted;
  // 직전 알림 뒤 움직인 거리 (논리 픽셀)
  final ValueChanged<Offset> onDragged;
  final VoidCallback onDragEnded;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) {
          BsHaptics.selection();
          onDragStarted();
        },
        onPanUpdate: (DragUpdateDetails details) => onDragged(details.delta),
        onPanEnd: (_) => onDragEnded(),
        onPanCancel: onDragEnded,
      ),
    );
  }
}
