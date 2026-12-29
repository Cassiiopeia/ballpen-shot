import 'package:flutter/widgets.dart';

import 'bs_colors.dart';

/// 글자 토큰: 위계는 굵기와 크기로 (회색 농도로 만들지 않음)
abstract final class BsTypography {
  // 이 글자 배율부터 큰 글자 배치 (옆에 두면 글이 잘려 아래로 쌓음)
  static const double _largeTextScale = 1.3;

  static bool isLargeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= _largeTextScale;

  // 바탕 판 없이 영상 위에 놓는 글자의 어두운 번짐 (밝은 하늘·잔디에서 읽힘)
  static const List<Shadow> onVideoShadows = <Shadow>[
    Shadow(color: BsColors.handleOutline, blurRadius: 4),
    Shadow(color: BsColors.videoOverlayFill, blurRadius: 12),
  ];

  // 저장 화면의 큰 진행률
  static const TextStyle exportPercent = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w700,
    height: 1.1,
    color: BsColors.textPrimary,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  // 홈 앱 이름
  static const TextStyle display = TextStyle(
    fontSize: 34,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -1,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 새 버전 안내 제목: 렌더 장면 아래 얇고 큰 말
  static const TextStyle stageTitle = TextStyle(
    fontSize: 32,
    height: 1.25,
    fontWeight: FontWeight.w300,
    letterSpacing: -0.5,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 무대 화면 설명: 제목 아래 한두 줄
  static const TextStyle stageBody = TextStyle(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.2,
    color: BsColors.textSecondary,
    decoration: TextDecoration.none,
  );
  // 탭 화면 제목
  static const TextStyle largeTitle = TextStyle(
    fontSize: 24,
    height: 1.25,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 시트·대화상자 큰 말 (2줄까지)
  static const TextStyle headline = TextStyle(
    fontSize: 24,
    height: 1.3,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 상단 바 가운데 제목
  static const TextStyle barTitle = TextStyle(
    fontSize: 18,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 판 제목·줄 이름·묶음 머리글
  static const TextStyle sectionTitle = TextStyle(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  static const TextStyle body = TextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 판 밖 구역 이름
  static const TextStyle sectionLabel = TextStyle(
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: BsColors.textMeta,
    decoration: TextDecoration.none,
  );
  // 칩·작은 버튼
  static const TextStyle label = TextStyle(
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 재생 시간 큰 숫자 (자릿수가 바뀌어도 폭이 흔들리지 않게 고정폭 숫자)
  static const TextStyle timecode = TextStyle(
    fontSize: 26,
    height: 1.1,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.5,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 시각·보조 값
  static const TextStyle meta = TextStyle(
    fontSize: 13,
    height: 1.35,
    fontWeight: FontWeight.w500,
    color: BsColors.textMeta,
    decoration: TextDecoration.none,
  );
  // 영상 위·탭 줄의 가장 작은 글자 (12 미만 금지)
  static const TextStyle caption = TextStyle(
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
}
