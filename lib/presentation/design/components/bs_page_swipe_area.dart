import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/widgets.dart';

/// PageView 바깥 영역을 밀어도 쪽이 넘어가게 함 (PageView 를 직접 미는 것과 같은 물리)
/// 안쪽 누르기(건너뛰기 버튼 등)는 그대로, 가로 밀기만 가져감
class BsPageSwipeArea extends StatefulWidget {
  const BsPageSwipeArea({
    super.key,
    required this.controller,
    required this.child,
  });

  final PageController controller;
  final Widget child;

  @override
  State<BsPageSwipeArea> createState() => _BsPageSwipeAreaState();
}

class _BsPageSwipeAreaState extends State<BsPageSwipeArea> {
  Drag? _drag;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // 쪽 넘김 의미는 PageView 가 이미 알림
      excludeFromSemantics: true,
      onHorizontalDragStart: (DragStartDetails details) =>
          _drag = widget.controller.position.drag(details, () => _drag = null),
      onHorizontalDragUpdate: (DragUpdateDetails details) =>
          _drag?.update(details),
      onHorizontalDragEnd: (DragEndDetails details) => _drag?.end(details),
      onHorizontalDragCancel: () => _drag?.cancel(),
      child: widget.child,
    );
  }
}
