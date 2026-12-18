import 'package:flutter/widgets.dart';

/// 장면 그림 색: 첫 실행 소개와 분석 장면의 저녁 하늘·언덕·잔디 (앱 테마는 어두운 모드뿐)
abstract final class BsSceneColors {
  // 하늘 위 > 아래
  static const Color skyTop = Color(0xff0b1030);
  static const Color skyHorizon = Color(0xff3a2a5c);
  // 지평선 해 번짐
  static const Color sunGlow = Color(0x66ff9a62);
  // 노을 빛 가장자리 (같은 색, 투명)
  static const Color sunGlowClear = Color(0x00ff9a62);
  static const Color star = Color(0xccffffff);
  // 먼 언덕 > 가까운 언덕
  static const Color hillFar = Color(0xff1d2447);
  static const Color hillMiddle = Color(0xff16301f);
  static const Color hillNear = Color(0xff0f2417);
  // 멀리 있는 그린과 깃발
  static const Color green = Color(0xff2f7a45);
  static const Color flagPole = Color(0xffe8e8e8);
  static const Color flagCloth = Color(0xffff3b30);
  static const Color mist = Color(0x14ffffff);
  // 공 그림자
  static const Color ballShadow = Color(0x59000000);
}
