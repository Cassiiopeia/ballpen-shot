import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';

/// 화면 전환 경로: 페이드 + 살짝 확대
class BsFadeScaleRoute<T> extends PageRouteBuilder<T> {
  BsFadeScaleRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: BsMotion.slow,
        reverseTransitionDuration: BsMotion.normal,
        pageBuilder: (BuildContext context, _, _) => builder(context),
        transitionsBuilder: buildFadeScaleTransition,
      );

  /// 등장 진행률 > 불투명도 0..1, 배율 enterScale..1
  static Widget buildFadeScaleTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final Animation<double> curvedAnimation = CurvedAnimation(
      parent: animation,
      curve: BsMotion.curve,
      reverseCurve: BsMotion.curve.flipped,
    );
    return FadeTransition(
      opacity: curvedAnimation,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: BsMotion.enterScale,
          end: 1,
        ).animate(curvedAnimation),
        child: child,
      ),
    );
  }
}
