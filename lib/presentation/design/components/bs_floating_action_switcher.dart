import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';

/// 아래 떠 있는 버튼 자리 교체: 아래 끝을 맞춘 채 페이드 + 살짝 커지며 등장 (높이가 다른 버튼·작업 줄끼리)
/// 바꿀 때마다 childKey를 바꿈
class BsFloatingActionSwitcher extends StatelessWidget {
  const BsFloatingActionSwitcher({
    super.key,
    required this.childKey,
    required this.child,
  });

  final Key childKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      layoutBuilder: (Widget? currentChild, List<Widget> previousChildren) =>
          Stack(
            alignment: Alignment.bottomCenter,
            children: <Widget>[...previousChildren, ?currentChild],
          ),
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: BsMotion.enterScale,
                end: 1,
              ).animate(animation),
              child: child,
            ),
          ),
      child: KeyedSubtree(key: childKey, child: child),
    );
  }
}
