import 'dart:ui';

import 'bs_colors.dart';

/// 면 스타일: 단색 채움, 판·안쪽 판은 1px 선 (그림자 없음)
/// panel: 화면 위 판, raised: 판·시트 안의 판, videoOverlay: 영상 위 검정 반투명 조작부, floatingBar: 격자 위 떠 있는 작업 줄
class BsSurfaceStyle {
  const BsSurfaceStyle({
    required this.fillColor,
    this.borderColor = BsColors.transparent,
  });

  final Color fillColor;
  final Color borderColor;

  static const BsSurfaceStyle panel = BsSurfaceStyle(
    fillColor: BsColors.card,
    borderColor: BsColors.line,
  );

  static const BsSurfaceStyle raised = BsSurfaceStyle(
    fillColor: BsColors.raised,
    borderColor: BsColors.line,
  );

  static const BsSurfaceStyle videoOverlay = BsSurfaceStyle(
    fillColor: BsColors.videoOverlayFill,
  );

  static const BsSurfaceStyle floatingBar = BsSurfaceStyle(
    fillColor: BsColors.floatingBarFill,
    borderColor: BsColors.line,
  );
}
