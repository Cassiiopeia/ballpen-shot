import 'package:flutter/widgets.dart';

/// 움직임 토큰: 화면 전환 160~320ms, ease-out·튕김 곡선, 눌림·등장·선택·삭제 배율, 길게 누르기 반복
abstract final class BsMotion {
  // 눌림: 줄어드는 시간, 튕겨 돌아오는 시간
  static const Duration pressDown = Duration(milliseconds: 90);
  static const Duration pressRelease = Duration(milliseconds: 260);
  // 시트 올라오기(감속, 되튐 없음)·닫기
  static const Duration sheetEnter = Duration(milliseconds: 250);
  static const Duration sheetExit = Duration(milliseconds: 250);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  // 탭 표시 선 이동 0.28초
  static const Duration tabSlide = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 320);
  // 가위 아이콘이 한 번 오므렸다 펴지는 시간
  static const Duration iconSnip = Duration(milliseconds: 280);
  // 필름 손잡이를 잡고 이만큼 멈추면 확대
  static const Duration filmZoomHold = Duration(milliseconds: 350);
  // 길게 누르는 동안 반복 실행 간격 (프레임 연속 이동, 초당 10장)
  static const Duration holdRepeatInterval = Duration(milliseconds: 100);
  // 착지 안내: 선 잔상이 갔다 돌아오는 주기, 옮긴 뒤 확인 표시 시간, 손잡이가 옅어지기까지
  static const Duration landingGuidePeriod = Duration(milliseconds: 2600);
  // 남은 분석 골프공: 빛이 꺼지는 시간, 가득 찰 때 훑는 시간
  static const Duration countBallOff = Duration(milliseconds: 450);
  static const Duration countRefill = Duration(milliseconds: 900);
  static const Duration landingDoneHold = Duration(milliseconds: 1100);
  static const Duration landingKnobIdle = Duration(seconds: 4);
  // 재생 버튼 숨쉬기 주기, 선택 표시 맥동 주기
  static const Duration breathingPeriod = Duration(milliseconds: 2400);
  static const Duration markerPulsePeriod = Duration(milliseconds: 2600);
  // 나타나는 페이드, 판·글 첫 진입 (design-system: motion-fade-in 200ms, motion-enter 320ms, 위로 8)
  static const Duration fadeIn = Duration(milliseconds: 200);
  static const Duration enter = Duration(milliseconds: 320);
  static const double enterRiseDistance = 8;
  // 저장 완료 빛이 선 하나를 지나가는 시간
  static const Duration exportLightPerLine = Duration(milliseconds: 1600);
  // 저장 완료: 어둡던 장면이 밝아지며 글자·버튼이 바뀌는 시간
  static const Duration exportReveal = Duration(milliseconds: 550);
  // 막대·진행 장면이 값을 따라가는 시간 (motion-fill 600ms)
  static const Duration fill = Duration(milliseconds: 600);
  // 무대 화면: 제목 > 설명 > 버튼이 차례로 올라오는 사이
  // 첫 실행 선 고르기: 완성된 선에 빛을 다시 보내는 주기
  // 첫 실행 글: 클로즈업의 공을 가리지 않게 공이 떠난 뒤 등장 (영상 타격 1.5초)
  static const Duration introTextDelay = Duration(milliseconds: 1900);
  static const Duration linePreviewPeriod = Duration(seconds: 4);
  static const Duration stageStep = Duration(milliseconds: 90);
  // 탐색 장면: 찾은 점 > 선 > 제 색까지 한 번, 다음 영상으로 녹아 바뀜
  static const Duration searchFound = Duration(milliseconds: 1600);
  static const Duration searchSceneSwap = Duration(milliseconds: 600);
  // 탐색 빛이 다시 그려지는 간격 (초당 15회: 분석 속도를 빼앗지 않게)
  static const Duration searchLightStep = Duration(milliseconds: 66);
  // 무대 화면의 빛 한 줄기: 한 바퀴(지나감 + 쉼), 그중 지나가는 비율
  static const Duration lightSweepPeriod = Duration(milliseconds: 3600);
  // 순서대로 등장할 때 항목 사이 지연
  static const Duration staggerStep = Duration(milliseconds: 40);
  // 분석이 끝난 칸에 궤적이 그려지며 나타나는 시간
  // 분석 시트에서 찾은 선을 보여 주는 시간
  static const Duration foundLineHold = Duration(seconds: 2);
  static const Duration flightReveal = Duration(milliseconds: 700);
  // 분석 진행 표시 고리 한 바퀴 회전 시간 (분석이 돌고 있음을 보여 주는 움직임)
  static const Duration activityRotation = Duration(milliseconds: 1600);
  // 뼈대 화면 맥동: 옅어지는 데 걸리는 시간 (돌아오는 시간도 같음)
  static const Duration skeletonPulse = Duration(milliseconds: 900);
  static const double skeletonMinimumOpacity = 0.5;
  // 끌기 선택 자동 스크롤 박자 (약 60fps)
  static const Duration dragAutoScrollTick = Duration(milliseconds: 16);

  // cubic-bezier(.2,.8,.2,1)
  static const Curve curve = Cubic(0.2, 0.8, 0.2, 1);
  // easeOutBack보다 넘침이 작은 튕김
  static const Curve spring = Cubic(0.34, 1.3, 0.64, 1);

  // 눌림 상태 축소 배율: 버튼, 판·줄
  static const double pressedScale = 0.96;
  static const double surfacePressedScale = 0.98;
  // 동작 줄이기에서 눌림을 알리는 불투명도
  static const double reducedMotionPressedOpacity = 0.6;
  // 지금 누를 수 없는 주 버튼 (가져오는 중)
  static const double disabledControlOpacity = 0.4;
  // 화면·대화상자 등장 시작 배율
  static const double enterScale = 0.96;
  // 고른 격자 칸 축소 배율
  static const double selectedTileScale = 0.92;
  // 삭제로 사라지는 칸의 끝 배율
  static const double exitScale = 0.8;

  /// 시스템 '동작 줄이기'가 켜져 있는지 (켜져 있으면 맥동·이동 효과를 끔)
  static bool isReduced(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      // iOS '동작 줄이기' 는 disableAnimations 없이 reduceMotion 으로만 전달
      (View.maybeOf(
            context,
          )?.platformDispatcher.accessibilityFeatures.reduceMotion ??
          false);

  /// 동작 줄이기면 0, 아니면 원래 지속 시간
  static Duration resolve(BuildContext context, Duration duration) =>
      isReduced(context) ? Duration.zero : duration;
}
