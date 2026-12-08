import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../tokens/bs_motion.dart';

/// 화면 전환 경로: 페이드 + 살짝 확대
/// iOS 에서 canSwipeBack 이면 옆으로 밀려 들어오고 왼쪽 가장자리를 밀어 뒤로 가기
class BsFadeScaleRoute<T> extends PageRouteBuilder<T> {
  BsFadeScaleRoute({required WidgetBuilder builder, this.canSwipeBack = true})
    : super(
        transitionDuration: BsMotion.slow,
        reverseTransitionDuration: BsMotion.normal,
        pageBuilder: (BuildContext context, _, _) => builder(context),
        transitionsBuilder: buildFadeScaleTransition,
      );

  final bool canSwipeBack;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!canSwipeBack || defaultTargetPlatform != TargetPlatform.iOS) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      this,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }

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
