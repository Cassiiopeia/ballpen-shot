import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_spacing.dart';

/// 영상 위 끌기 손잡이: 아이콘 하나, 누르는 곳 48, 잡는 순간 햅틱
class BsDragGrip extends StatelessWidget {
  const BsDragGrip({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onDragStarted,
    required this.onDragged,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onDragStarted;
  // 직전 알림 뒤 움직인 거리 (논리 픽셀)
  final ValueChanged<Offset> onDragged;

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
        child: SizedBox.square(
          dimension: BsSizes.touchTarget,
          child: Icon(
            icon,
            size: BsSizes.iconSmall,
            color: BsColors.textPrimary,
            shadows: const <Shadow>[
              Shadow(color: BsColors.handleOutline, blurRadius: BsSpacing.xs),
            ],
          ),
        ),
      ),
    );
  }
}
