import 'package:flutter/painting.dart';

import 'bs_colors.dart';

/// 글자 토큰: 크기 8단계, 기본 색 textPrimary
abstract final class BsTypography {
  // 홈 큰 문구
  static const TextStyle display = TextStyle(
    fontSize: 34,
    height: 1.15,
    fontWeight: FontWeight.w600,
    letterSpacing: -1,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 화면 큰 제목 (보관함·설정)
  static const TextStyle largeTitle = TextStyle(
    fontSize: 30,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  static const TextStyle title = TextStyle(
    fontSize: 28,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  static const TextStyle headline = TextStyle(
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  // 묶음 제목 (날짜 머리글 등): headline보다 작고 body·label보다 위계가 높음
  static const TextStyle sectionTitle = TextStyle(
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  static const TextStyle body = TextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
  static const TextStyle label = TextStyle(
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w600,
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
  static const TextStyle caption = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w500,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
}
