import 'package:flutter/animation.dart';

/// 움직임 토큰: 지속 시간 200~320ms 안팎, ease-out 곡선, 눌림 배율
abstract final class BsMotion {
  // 눌림 효과 0.16초
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 320);

  // cubic-bezier(.2,.8,.2,1)
  static const Curve curve = Cubic(0.2, 0.8, 0.2, 1);
  // easeOutBack보다 넘침이 작은 튕김
  static const Curve spring = Cubic(0.34, 1.3, 0.64, 1);

  // 눌림 상태 축소 배율
  static const double pressedScale = 0.94;
  // 화면·대화상자 등장 시작 배율
  static const double enterScale = 0.96;
}
