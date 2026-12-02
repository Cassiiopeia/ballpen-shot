import 'dart:ui';

import 'bs_colors.dart';

/// 면 스타일: 단색 채움 + 1px 선 (블러·그라데이션·반사광 없음)
/// panel: 일반 화면 위 단색 면, videoOverlay: 영상 위 검정 반투명 조작부
class BsSurfaceStyle {
  const BsSurfaceStyle({required this.fillColor, required this.borderColor});

  final Color fillColor;
  final Color borderColor;

  static const BsSurfaceStyle panel = BsSurfaceStyle(
    fillColor: BsColors.surfaceRaised,
    borderColor: BsColors.separatorLine,
  );

  // 채움 없이 1px 선만 (보조 조작 버튼)
  static const BsSurfaceStyle outlined = BsSurfaceStyle(
    fillColor: BsColors.transparent,
    borderColor: BsColors.separatorLine,
  );

  static const BsSurfaceStyle videoOverlay = BsSurfaceStyle(
    fillColor: BsColors.videoOverlayFill,
    borderColor: BsColors.transparent,
  );
}
