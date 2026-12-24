import 'dart:ui';

/// 저장 장면(해 진 골프장) 색: 하늘·숲·잔디·깃발·공
abstract final class BsSceneColors {
  static const Color skyTop = Color(0xff020714);
  static const Color skyHorizon = Color(0xff10233f);
  // 지평선 위 옅은 푸른 빛
  static const Color skyGlow = Color(0x335a82dc);
  static const Color treeLine = Color(0xff07140f);
  static const Color ground = Color(0xff0b2a16);
  static const Color stripe = Color(0xff10391d);
  static const Color fairway = Color(0x3346a050);
  static const Color green = Color(0xff2b7a3c);
  static const Color flagPole = Color(0xffe8e8e8);
  static const Color flag = Color(0xffff3b30);
  static const Color ballLight = Color(0xffffffff);
  static const Color ballShade = Color(0xff5d6670);
  static const Color ballDimple = Color(0x2646505c);
  // 착지 물결
  static const Color ripple = Color(0x80ffffff);
  static const Color shadow = Color(0xaa000000);
  static const Color transparent = Color(0x00000000);
}
