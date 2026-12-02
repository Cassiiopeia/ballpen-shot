/// 간격 토큰 (논리 픽셀)
abstract final class BsSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  // 화면 좌우 가장자리 여백
  static const double screenEdge = 16;
}

/// 크기 토큰: 컴포넌트 고정 크기, 아이콘, 테두리, 블러 (논리 픽셀)
abstract final class BsSizes {
  static const double toolButton = 60;
  static const double optionTileHeight = 76;
  static const double iconButton = 44;
  static const double swatch = 36;
  static const double optionBandHeight = 108;
  // 궤적 점 손잡이 반지름
  static const double handleRadius = 11;
  // 터치 대상 최소 한 변
  static const double touchTarget = 44;

  static const double pillButtonHeight = 48;
  // 작은 알약 버튼·거르기 칩 높이
  static const double compactPillHeight = 36;
  // 격자 칸 선택 표시 지름
  static const double selectionMark = 22;
  static const double selectionMarkStrokeWidth = 2;
  static const double icon = 22;
  static const double iconSmall = 18;
  // 칸 딱지 안 아이콘·진행 원 한 변
  static const double tileBadgeIcon = 12;
  static const double borderWidth = 1;
  // 유리 상단 반사광이 퍼지는 높이 비율 (면 높이 대비)
  static const double glassSheenExtent = 0.28;

  // 점 손잡이: 테두리 굵기, 드래그 중 확대 링 반지름
  static const double handleStrokeWidth = 2;
  static const double handleDragRingRadius = 34;
  // 점 손잡이: 어두운 외곽선 굵기, 가운데 점 반지름
  static const double handleOutlineWidth = 1;
  static const double handleCenterDotRadius = 1.5;
  // 편집 안내선 굵기
  static const double guideLineWidth = 1.5;
  // 확인 대화상자 최대 폭
  static const double dialogMaxWidth = 320;
  // 분석 대기열 목록 한 줄 높이, 목록이 이보다 길면 스크롤 (4줄)
  static const double queueRowHeight = 48;
  static const double queueListMaxHeight = 192;
  // 진행 표시 원 선 굵기
  static const double progressStrokeWidth = 2.5;
}
