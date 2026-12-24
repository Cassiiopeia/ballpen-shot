import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';

/// 같은 자리의 내용 교체 (아이콘·짧은 글자): 작게 나타나 튕기며 제 크기로, child의 key가 바뀔 때 재생
/// 시스템 '동작 줄이기'면 바로 바뀜
class BsSwapTransition extends StatelessWidget {
  const BsSwapTransition({super.key, required this.child});

  final Widget child;

  // 새 내용이 나타나기 시작하는 배율
  static const double _enterScale = 0.5;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: _enterScale, end: 1).animate(
                CurvedAnimation(parent: animation, curve: BsMotion.spring),
              ),
              child: child,
            ),
          ),
      child: child,
    );
  }
}
