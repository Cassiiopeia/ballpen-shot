import 'package:flutter/animation.dart';

/// 움직임 토큰: 지속 시간, 곡선, 눌림 배율
abstract final class BsMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 400);

  static const Curve curve = Curves.easeOutCubic;
  // easeOutBack보다 넘침이 작은 튕김
  static const Curve spring = Cubic(0.34, 1.3, 0.64, 1);

  // 눌림 상태 축소 배율
  static const double pressedScale = 0.96;
  // 화면·대화상자 등장 시작 배율
  static const double enterScale = 0.96;
}
