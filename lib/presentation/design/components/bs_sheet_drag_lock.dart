import 'package:flutter/widgets.dart';

/// 잠긴 동안 세로 끌기를 가로채 하단 시트가 끌려 닫히지 않게 함
class BsSheetDragLock extends StatelessWidget {
  const BsSheetDragLock({
    super.key,
    required this.isLocked,
    required this.child,
  });

  final bool isLocked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragStart: isLocked ? (_) {} : null,
      onVerticalDragUpdate: isLocked ? (_) {} : null,
      child: child,
    );
  }
}
