import 'package:flutter/widgets.dart';

/// 아래로 끌어 닫기: 화면 안에 붙은 판(편집 옵션 시트)용, 안쪽 스크롤이 쓰는 끌기는 가로채지 않음
class BsSwipeDownDismiss extends StatefulWidget {
  const BsSwipeDownDismiss({
    super.key,
    required this.onDismissed,
    required this.child,
  });

  final VoidCallback onDismissed;
  final Widget child;

  // 닫는 기준: 아래로 끈 거리 또는 놓을 때의 속도
  static const double dismissDragPixels = 48;
  static const double dismissFlingPixelsPerSecond = 500;

  @override
  State<BsSwipeDownDismiss> createState() => _BsSwipeDownDismissState();
}

class _BsSwipeDownDismissState extends State<BsSwipeDownDismiss> {
  double _draggedDownPixels = 0;

  void _onDragEnd(DragEndDetails details) {
    final bool isFlungDown =
        (details.primaryVelocity ?? 0) >
        BsSwipeDownDismiss.dismissFlingPixelsPerSecond;
    if (isFlungDown ||
        _draggedDownPixels > BsSwipeDownDismiss.dismissDragPixels) {
      widget.onDismissed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _draggedDownPixels = 0,
      onVerticalDragUpdate: (DragUpdateDetails details) =>
          _draggedDownPixels += details.primaryDelta ?? 0,
      onVerticalDragEnd: _onDragEnd,
      child: widget.child,
    );
  }
}
