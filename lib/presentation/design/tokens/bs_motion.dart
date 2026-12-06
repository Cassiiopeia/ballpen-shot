import 'package:flutter/widgets.dart';

/// 움직임 토큰: 지속 시간 200~320ms 안팎, ease-out 곡선, 눌림·등장·선택·삭제 배율, 편집 겹침 자동 숨김
abstract final class BsMotion {
  // 눌림 효과 0.16초
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  // 탭 표시 선 이동 0.28초
  static const Duration tabSlide = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 320);
  // 편집 화면 위 줄·스크럽 줄: 손 뗀 뒤 자동 숨김까지 2.5초, 나타나고 사라지는 페이드 0.25초
  static const Duration chromeAutoHideDelay = Duration(milliseconds: 2500);
  static const Duration chromeFade = Duration(milliseconds: 250);
  // 재생 버튼 숨쉬기 주기, 선택 표시 맥동 주기
  static const Duration breathingPeriod = Duration(milliseconds: 2400);
  static const Duration markerPulsePeriod = Duration(milliseconds: 2600);
  // 순서대로 등장할 때 항목 사이 지연
  static const Duration staggerStep = Duration(milliseconds: 40);
  // 분석이 끝난 칸에 궤적이 그려지며 나타나는 시간
  static const Duration flightReveal = Duration(milliseconds: 700);
  // 분석 진행 표시 고리 한 바퀴 회전 시간 (분석이 돌고 있음을 보여 주는 움직임)
  static const Duration activityRotation = Duration(milliseconds: 1600);
  // 끌기 선택 자동 스크롤 박자 (약 60fps)
  static const Duration dragAutoScrollTick = Duration(milliseconds: 16);

  // cubic-bezier(.2,.8,.2,1)
  static const Curve curve = Cubic(0.2, 0.8, 0.2, 1);
  // easeOutBack보다 넘침이 작은 튕김
  static const Curve spring = Cubic(0.34, 1.3, 0.64, 1);

  // 눌림 상태 축소 배율
  static const double pressedScale = 0.94;
  // 화면·대화상자 등장 시작 배율
  static const double enterScale = 0.96;
  // 고른 격자 칸 축소 배율
  static const double selectedTileScale = 0.92;
  // 삭제로 사라지는 칸의 끝 배율
  static const double exitScale = 0.8;

  /// 시스템 '동작 줄이기'가 켜져 있는지 (켜져 있으면 맥동·이동 효과를 끔)
  static bool isReduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// 동작 줄이기면 0, 아니면 원래 지속 시간
  static Duration resolve(BuildContext context, Duration duration) =>
      isReduced(context) ? Duration.zero : duration;
}
