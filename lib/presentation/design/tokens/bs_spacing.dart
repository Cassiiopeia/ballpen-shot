/// 간격 토큰 (논리 픽셀)
abstract final class BsSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  // 화면 좌우 가장자리 여백 (아래 떠 있는 요소의 좌우·아래 여백도 같음)
  static const double screenEdge = 16;
  // 아래 떠 있는 요소끼리 쌓을 때 사이 (분석 줄 > 영상 고르기, 삭제 알림)
  static const double floatingStackGap = 8;
}

/// 크기 토큰: 컴포넌트 고정 크기, 아이콘, 테두리, 블러 (논리 픽셀)
abstract final class BsSizes {
  // 편집 옵션 시트: 높이는 내용만큼, 최대 높이(넘으면 스크롤), 화면 높이 대비 최대 비율
  static const double editorPanelMaxHeight = 188;
  static const double optionSheetMaxScreenFraction = 0.35;
  // 편집 영상 위 얇은 스크럽 줄 높이
  static const double scrubStripHeight = 44;
  // 편집 아래 유리 면 위쪽 비움 (유리 면 밖, 안쪽 위 여백 BsSpacing.sm과 합쳐 28)
  static const double editorBottomPanelTopGap = 20;
  // 아래 탭 줄 높이
  static const double tabBarHeight = 52;
  // 탭 선택 표시 선 굵기
  static const double tabIndicatorHeight = 2;
  static const double iconButton = 44;
  static const double swatch = 36;
  // 필름 줄 (#313): 썸네일 칸 하나의 가로·세로, 가운데 재생 위치 선 굵기
  static const double filmCellWidth = 24;
  static const double filmHeight = 30;
  static const double filmPlayheadWidth = 3;
  // 눈금자 높이, 프레임 하나가 차지하는 가로 길이
  static const double rulerHeight = 44;
  static const double rulerFramePixels = 4;
  // 재생 탭: 속도 선택 기본 폭 (남는 폭은 보기 칩과 반씩)
  static const double speedControlWidth = 168;
  // 색상 탭: 견본 옆 그라데이션 칸 최소 폭 (모자라면 견본 아래 줄로)
  static const double gradientFieldMinWidth = 96;
  // 프레임 이동 버튼 크기
  static const double stepButtonHeight = 36;
  static const double stepButtonWidth = 48;
  // 분석 방식 카드 높이 (이름 두 줄 + 예상 시간)
  static const double analysisMethodCardHeight = 68;
  // 프리셋 큰 미리보기 카드
  static const double presetCardWidth = 104;
  static const double presetCardHeight = 88;
  // 아래에서 올라오며 등장하는 거리
  static const double riseInDistance = 6;
  // 선택한 점 손잡이: 큰 고리 반지름, 고리 굵기, 가운데 점 반지름
  static const double selectedHandleRadius = 14;
  static const double selectedHandleStrokeWidth = 3;
  static const double selectedHandleCenterDotRadius = 2.5;
  // 궤적 점 손잡이 반지름
  static const double handleRadius = 11;
  // 터치 대상 최소 한 변
  static const double touchTarget = 44;
  // 끌기 선택 중 자동 스크롤이 시작되는 위·아래 끝 구간 높이
  static const double dragAutoScrollEdge = 72;
  // 자동 스크롤 구간 맨 끝에서의 한 박자 이동 거리
  static const double dragAutoScrollMaximumStep = 16;

  static const double pillButtonHeight = 48;
  // 아래 떠 있는 주 요소 높이: 영상 고르기 버튼, 선택 모드 작업 줄
  static const double floatingBarHeight = 56;
  // 아래 떠 있는 분석 줄 높이 (영상 고르기 위)
  static const double floatingStatusBarHeight = 48;
  // 얇은 진행 막대 굵기 (보관함 칸 아래, 분석 줄, 편집기 단계 막대)
  static const double progressBarThickness = 3;
  // 편집 화면 분석 표시를 펼쳤을 때 최대 폭
  static const double analysisPanelMaxWidth = 300;
  // 분석 목록 시트 한 줄의 샷 그림 한 변
  static const double analysisRowThumbnail = 44;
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

  // 점 손잡이: 테두리 굵기, 드래그 중 확대 링 반지름
  static const double handleStrokeWidth = 2;
  static const double handleDragRingRadius = 34;
  // 끌기 확대경 (#316): 지름, 초점 <-> 중심 거리(손가락 위), 흰 테두리 굵기
  static const double loupeDiameter = 104;
  static const double loupeFocalDistance = 72;
  static const double loupeBorderWidth = 2;
  // 확대경 가운데 십자: 선 굵기, 가운데 빈 반경, 갈래 길이
  static const double loupeCrosshairWidth = 1.5;
  static const double loupeCrosshairGap = 4;
  static const double loupeCrosshairArm = 8;
  // 점 손잡이: 어두운 외곽선 굵기, 가운데 점 반지름
  static const double handleOutlineWidth = 1;
  static const double handleCenterDotRadius = 1.5;
  // 편집 안내선 굵기
  static const double guideLineWidth = 1.5;
  // 확인 대화상자 최대 폭
  static const double dialogMaxWidth = 320;
  // 분석 목록 한 줄 높이, 목록이 이보다 길면 스크롤 (5줄)
  static const double queueRowHeight = 60;
  static const double queueListMaxHeight = 300;
  // 진행 표시 원 선 굵기
  static const double progressStrokeWidth = 2.5;
  // 권한 시트 그림 한 변
  static const double permissionIllustration = 112;
}
