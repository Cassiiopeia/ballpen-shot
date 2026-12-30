/// 간격 토큰 (논리 픽셀)
abstract final class BsSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  // 구역 사이 (앞 판 > 다음 구역 이름)
  static const double xxl = 32;
  static const double huge = 40;
  // 판 안쪽 여백. screenEdge 와 합친 32 가 화면의 두 번째 글 시작선
  static const double cardInset = 16;
  // 시트 안 좌우 여백
  static const double sheetEdge = 24;
  // 화면 좌우 가장자리 여백 (아래 떠 있는 요소의 좌우·아래 여백도 같음)
  static const double screenEdge = 16;
  // 아래 떠 있는 요소끼리 쌓을 때 사이 (남은 수 알약 > 영상 고르기, 삭제 알림)
  static const double floatingStackGap = 8;
}

/// 크기 토큰: 컴포넌트 고정 크기, 아이콘, 테두리, 블러 (논리 픽셀)
abstract final class BsSizes {
  // 편집 옵션 시트 높이: 탭 내용만큼 (넘으면 스크롤), 최대는 상한과 화면 높이 대비 비율 중 작은 값
  // 상한은 가장 큰 탭(프리셋)의 압축한 내용 높이 (#414), 최소는 색상 탭 두 줄 높이 (묶음을 바꿀 때 영상이 덜 흔들리게)
  static const double editorPanelMinHeight = 120;
  static const double editorPanelMaxHeight = 200;
  static const double optionSheetMaxScreenFraction = 0.30;
  // 편집 필름 줄 속도 버튼 폭: 1x·0.5x·0.25x 중 가장 긴 문구가 줄어 들어가는 고정 폭 (필름 폭을 화면의 70% 이상으로 지킴, #414)
  static const double playbackSpeedButtonWidth = 56;
  // 편집 아래 판 필름 줄·재생 줄 높이
  static const double scrubStripHeight = touchTarget;
  // 편집 영상 위 타구·상황 줄 높이 (영상 위에 겹쳐 아래 판 높이를 줄임, #407)
  static const double editorVideoContextStripHeight = touchTarget;
  // 편집 영상 좌우 밀기: 프레임 한 장을 넘기는 화면 거리
  static const double frameSwipePixels = 10;
  // 아래 탭 줄 높이
  static const double tabBarHeight = 48;
  // 탭 선택 표시 선 굵기
  static const double tabIndicatorHeight = 2;
  // 원형 버튼 보이는 지름 (누름 영역은 touchTarget)
  static const double iconButton = 36;
  // 목록 줄 최소 높이: 이름만 / 설명 있음
  static const double listRowMinHeight = 52;
  static const double describedRowMinHeight = 60;
  // 시트 선택 줄 최소 높이
  static const double sheetChoiceRowHeight = 60;
  // 목록 줄 아이콘 한 변
  static const double rowIcon = 24;
  // 시트 손잡이 가로·세로
  static const double sheetHandleWidth = 40;
  static const double sheetHandleHeight = 4;
  // 토글 가로·세로, 손잡이 둘레 여백
  static const double switchWidth = 56;
  static const double switchHeight = 32;
  static const double switchThumbInset = 4;
  static const double swatch = 32;
  // 색상 견본 좁은 누름 폭 (48 로 한 줄에 안 들어갈 때)
  static const double narrowSwatchWidth = 44;
  // 필름 손잡이를 잡고 멈추면 확대: 시간 축 배율, 확대된 필름 높이
  static const double filmZoomScale = 4;
  static const double zoomedFilmHeight = 40;
  // 필름 줄 (#313): 썸네일 칸 하나의 가로·세로, 가운데 재생 위치 선 굵기
  static const double filmCellWidth = 24;
  static const double filmHeight = 30;
  static const double filmPlayheadWidth = 3;
  // 자르기 필름 양 끝 손잡이 폭
  static const double trimHandleWidth = 16;
  // 색상 탭: 견본 옆 그라데이션 칸 최소 폭 (모자라면 견본 아래 줄로)
  static const double gradientFieldMinWidth = 96;
  // 단계 조절 버튼 크기
  static const double stepButtonHeight = 36;
  static const double stepButtonWidth = 48;
  // 분석 방식 카드 높이 (이름 두 줄 + 예상 시간)
  // 프리셋 큰 미리보기 카드
  static const double presetCardWidth = 96;
  static const double presetCardHeight = 48;
  // 지금 선 색 막대
  static const double currentColorWidth = 36;
  static const double currentColorHeight = 8;
  // 무대 화면 장면이 지키는 최소 높이: 글자를 크게 키우면 글·버튼 칸이 스크롤
  static const double stageMinimumSceneHeight = 180;
  // 아래에서 올라오며 등장하는 거리
  static const double riseInDistance = 8;
  // 터치 대상 최소 한 변
  static const double touchTarget = 48;
  // 상태 표시(진행 호·확인) 한 칸과 선 굵기
  static const double statusMark = 16;
  static const double statusMarkStroke = 1.75;
  // 세그먼트 보이는 높이가 누름 영역보다 위아래로 들어간 폭
  static const double segmentedTrackInset = 6;
  // 끌기 선택 중 자동 스크롤이 시작되는 위·아래 끝 구간 높이
  static const double dragAutoScrollEdge = 72;
  // 자동 스크롤 구간 맨 끝에서의 한 박자 이동 거리
  static const double dragAutoScrollMaximumStep = 16;

  // 화면·시트의 주 행동 버튼 높이
  static const double buttonHeight = 44;
  // 줄 안 버튼 높이
  static const double rowButtonHeight = 36;
  // 아래 떠 있는 주 요소 높이: 영상 고르기 버튼, 선택 모드 작업 줄
  static const double floatingBarHeight = 48;
  // 남은 분석 골프공: 머리 줄 크기, 시트 크기, 사이
  static const double countBall = 24;
  static const double countBallLarge = 48;
  static const double countBallGap = 6;
  // 남은 수만큼 시작 확인의 영상 그림
  static const double partialStartPreviewWidth = 88;
  static const double partialStartPreviewHeight = 128;
  // 분석 카드의 그림 + 진행 고리 지름
  static const double analysisCardRing = 52;
  // 얇은 진행 막대 굵기 (보관함 칸 아래, 분석 카드, 편집기 단계 막대)
  static const double progressBarThickness = 3;
  // 보관함 격자 칸 사이 틈
  static const double libraryTileGap = 1;
  // 칸 딱지의 확인 필요 점 지름
  static const double tileBadgeDot = 6;
  // 분석 목록 시트 한 줄의 샷 그림 한 변
  static const double analysisRowThumbnail = 44;
  // 거르기·고르기 칩 최소 높이
  static const double chipHeight = 32;
  // 격자 칸 선택 표시 지름
  static const double selectionMark = 22;
  static const double selectionMarkStrokeWidth = 2;
  static const double icon = 22;
  static const double iconSmall = 18;
  // 칸 딱지 안 아이콘·진행 원 한 변
  static const double tileBadgeIcon = 12;
  static const double borderWidth = 1;
  // 단계 슬라이더: 트랙 높이, 손잡이 지름, 단계 점 지름
  static const double stepSliderHeight = 56;
  static const double stepSliderThumb = 48;
  static const double stepSliderDot = 8;
  // 사용량 막대 굵기, 범례 점 지름
  static const double usageBarHeight = 8;
  static const double legendDot = 8;
  // 목록 줄 오른쪽에 놓는 두 칸 선택 폭
  static const double rowSegmentWidth = 136;
  // 설정 보관함 판 썸네일 한 변
  static const double settingsThumbnail = 64;

  // 초점 괄호 (#362): 선 굵기, 점 손잡이 반 변·갈래 길이, 끄는 중 반 변·갈래 길이 (손가락 둘레로 모서리가 보이게)
  static const double focusBracketWidth = 2;
  static const double handleBracketHalfExtent = 12;
  static const double handleBracketArmLength = 7;
  static const double dragBracketHalfExtent = 26;
  static const double dragBracketArmLength = 11;
  // 끌기 확대경 (#316, #362): 지름, 손가락과 띄울 거리, 흰 테두리 굵기
  static const double loupeDiameter = 132;
  static const double loupeFingerClearance = 40;
  static const double loupeBorderWidth = 2;
  // 확대경 가운데 조준 괄호: 반 변, 갈래 길이, 선 굵기
  static const double loupeAimHalfExtent = 16;
  static const double loupeAimArmLength = 7;
  static const double loupeAimWidth = 1.5;
  // 착지 손잡이 (#1057): 지름, 누름 반지름(48 이상), 착지점에서 떨어진 거리, 땅 고리 반폭
  static const double landingKnobDiameter = 56;
  static const double landingKnobHitRadius = 32;
  static const double landingKnobDistance = 88;
  static const double landingRingRadius = 18;
  // 영상 폭이 이보다 좁으면(옵션 시트 열림 등) 손잡이를 작게: 지름, 착지점에서 떨어진 거리 (누름 지름은 48 유지)
  static const double landingKnobSmallViewportWidth = 260;
  static const double landingKnobSmallDiameter = 40;
  static const double landingKnobSmallDistance = 64;
  static const double landingKnobSmallHitRadius = 24;
  // 점 손잡이: 괄호 어두운 외곽선 굵기, 선택 안 한 점 반지름·테두리 (굵은 선 위에서도 보이게), 누름 반경
  static const double handleOutlineWidth = 1;
  static const double handleDotRadius = 6;
  static const double handleDotOutlineWidth = 2;
  static const double handleHitRadius = 28;
  // 점 위 삭제(X) 버튼 중심을 점에서 띄우는 거리
  static const double pointRemoveBadgeClearance = 52;
  // 화면 가장자리에 붙는 도구 손잡이 폭 (테스트 빌드 개발자 도구)
  static const double edgeTabWidth = 24;
  // 편집 안내선 굵기
  static const double guideLineWidth = 1.5;
  // 확인 대화상자 최대 폭
  static const double dialogMaxWidth = 320;
  // 분석 목록 한 줄 높이, 목록이 이보다 길면 스크롤 (5줄)
  static const double queueRowHeight = 60;
  static const double queueListMaxHeight = 300;
  // 진행 표시 원 선 굵기
  static const double progressStrokeWidth = 2.5;
  // 마스코트 그림 한 변: 시트 머리, 빈 상태, 시작 화면
  static const double guideIllustration = 48;
  // 시트 머리의 큰 선 아이콘
  static const double sheetIcon = 72;
  // 빈 상태 묶음 아래 여백 (절반만큼 위로 올라감)
  static const double emptyStateLift = 96;
  // 시트의 실사 공 장면 높이 (3:4 틀이라 위아래 여백을 포함)
  static const double sheetBallScene = 184;
  // 저장 화면의 가는 진행 선 두께
  static const double exportTrackHeight = 2;
  // 저장 완료 빛의 굵기와 번짐
  static const double exportLightWidth = 6;
  static const double exportLightBlur = 4;
  // 가로 영상이 바탕과 만나는 위아래 경계를 녹이는 높이
  static const double exportEdgeFadeHeight = 40;
  // PRO 표식 높이(작게: 잠긴 자리 이름 옆, 크게: 제목 옆), 획 굵기
  static const double proMarkSmallHeight = 14;
  static const double proMarkHeight = 24;
  static const double proMarkStrokeWidth = 1.4;
  // 맨 위까지 채운 시트를 내렸을 때 손잡이·닫기 단추 뒤 그늘 높이
  static const double scrolledTopScrimHeight = 72;
  // 구매 직후 장면 높이 (화면 높이 대비 상한은 화면이 정함)
  static const double proCelebrationHeight = 520;
  // PRO 첫 화면 아래로 살짝 보이는 다음 카드의 높이
  static const double proPeekHeight = 104;
  // 설정 PRO 카드 최소 높이
  static const double proCardHeight = 128;
  // 구매 화면 그림 칸: 분석 영상 칸, 선 모양 칸, 효과 미리보기
  static const double proFilmWidth = 72;
  static const double proFilmHeight = 100;
  static const double proStyleTileHeight = 64;
  static const double proEffectHeight = 140;
  // 비교표 값 열 폭, 머리 앱 아이콘 한 변
  static const double proColumnWidth = 76;
  static const double proAppIcon = 32;
  // 분석 장면 높이 (분석 목록 시트 위 영상 장면, 궤적 대기 장면)
  static const double analysisSceneHeight = 160;
  // 분석 목록 시트 위 무대 장면 높이, 장면 아래가 시트 바탕에 녹는 높이
  static const double analysisStageHeight = 264;
  static const double analysisStageFadeHeight = 56;
  // 탐색 장면: 영상 가장자리가 배경에 녹는 폭, 빛 한 점의 반지름(장면 높이 대비), 점 반지름, 배경용 디코드 폭(작게 받아 키워 흐림 대신)
  static const double searchEdgeFeather = 28;
  static const double searchLightRadiusFraction = 0.3;
  // 빛 반지름 상한 (영상 폭 대비: 좁은 세로 영상에서 좌우로 넘치지 않게)
  static const double searchLightMaximumWidthFraction = 0.34;
  static const double searchPointRadius = 3.2;
  static const int searchBackdropDecodeWidth = 20;
  static const double heroIllustration = 320;
  // 소개 글·판·버튼 최대 폭 (태블릿에서 가운데 한 줄)
  static const double introContentMaxWidth = 560;
  // 소개 아래 글 영역 높이: 장면 글 쪽, 질문 쪽 (남는 높이는 모두 장면이 가짐, 안전 영역 제외)
  static const double introSceneTextBlockHeight = 232;
  static const double introQuestionsBlockHeight = 380;
  // 장면이 가질 최소 높이 비율
  static const double introSceneMinimumHeightFraction = 0.3;
  // 선 고르기 쪽 장면 높이: 화면 폭 대비, 화면 높이 대비 상한
  // 선 고르기 쪽에서 티샷 장면을 올리는 정도 (영상 높이 비율), 판 위 경계가 어두워지는 폭 (화면 높이 비율)
  static const double introLineSceneLiftFraction = 0.13;
  static const double introPanelFadeFraction = 0.08;
  // 첫 실행의 선이 글 위에서 옅어지는 구간 높이
  static const double introLineFadeHeight = 40;
  static const double introLineSceneHeightPerWidth = 0.77;
  static const double introLineSceneMaximumHeightFraction = 0.42;
}
