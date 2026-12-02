import 'package:flutter/painting.dart';

import 'bs_colors.dart';

/// 글자 토큰: 크기 6단계, 기본 색 textPrimary
abstract final class BsTypography {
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
  static const TextStyle caption = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w500,
    color: BsColors.textPrimary,
    decoration: TextDecoration.none,
  );
}
