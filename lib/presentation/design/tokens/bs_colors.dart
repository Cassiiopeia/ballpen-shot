import 'dart:ui';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 색 토큰: 그래파이트 바탕, 밝기와 1px 선으로 나누는 면 3단계, 흰색 강조, 선택 고리, 궤적 팔레트, 편집 아래 유리 면, 필름 줄
abstract final class BsColors {
  // 바탕 (그래파이트). 면은 밝기 차와 1px 선으로 구분 (그림자 없음)
  static const Color background = Color(0xff0d0d0f);
  // 코스 그림의 밤하늘: 장면 위로 하늘을 이어 그릴 때 (ball_course 윗부분 색)
  static const Color courseSky = Color(0xff040c20);
  // 렌더 영상의 검정 바탕과 이어지는 화면 바탕 (새 버전 안내)
  static const Color renderStage = Color(0xff000000);
  // 첫 실행 질문 쪽에서 장면을 가리는 정도
  static const double introQuestionsSceneDim = 0.62;
  // 첫 실행 선 고르기 판 뒤 장면 어둡기
  static const double introPanelSceneDim = 0.94;
  // 무대 화면의 빛 한 줄기 가운데 (overlay 합성: 검은 바탕은 그대로, 그려진 면만 밝아짐)
  static const Color lightSweep = Color(0xb3ffffff);
  // 탐색 장면: 채움 배경을 누르는 막, 무채색 영상을 누르는 막
  static const Color searchBackdropDim = Color(0xc7000000);
  // 쓴 공 자리(공 자국)와 테두리, 공이 채워질 때 훑는 빛
  static const Color countSocketShade = Color(0xff000000);
  // 가리개(dstIn)의 그대로 남기는 색 (알파만 씀)
  static const Color maskOpaque = Color(0xffffffff);
  static const Color countSocket = Color(0xff26262b);
  static const Color countSocketEdge = Color(0x66ffffff);
  static const Color countGlow = Color(0xb3ffffff);
  static const Color searchSceneDim = Color(0xad000000);
  // 유광 바닥에 비친 그림의 진하기 (불투명도만 씀)
  static const Color stageReflection = Color(0x47ffffff);
  // 영상 칸 빈 바탕
  static const Color surface = Color(0xff151518);
  // 판 (화면 위 카드)
  static const Color card = Color(0xff19191c);
  // 시트·대화상자
  static const Color sheet = Color(0xff1c1c20);
  // 판·시트 안의 판, 보조 버튼, 안 고른 칩
  static const Color raised = Color(0xff26262a);

  // 판·안쪽 판 1px 테두리: 선 색의 원본
  static const Color line = Color(0xff2a2a2f);
  // 판 안 줄 구분, 원형 버튼의 옅은 테두리
  static const Color separatorLine = line;
  // 칸 딱지의 확인 필요 점 (못 찾음, 후보, 적용 대기)
  static const Color attentionDot = Color(0xffffb020);
  // 저장 공간 막대의 임시 파일 (지울 수 있는 것에만 색)
  static const Color usageTemporary = Color(0xff4fd8ff);
  // 저장 공간 막대의 최근 삭제
  static const Color usageTrash = Color(0xffffb454);
  // 한 단계 진한 1px 선: 시트 윗변
  static const Color lineStrong = Color(0xff44444c);
  // 시트 손잡이: 흰색 24%
  static const Color sheetHandle = Color(0x3dffffff);
  // 영상 위 조작부 바탕: 검정 55% (흰 기운 없음)
  static const Color videoOverlayFill = Color(0x8c000000);
  // 유리 면 위 가장자리 반사광: 흰색 18%
  static const Color glassEdgeHighlight = Color(0x2effffff);
  // 격자 위 떠 있는 작업 줄 바탕: 판(card) 94% (뒤 격자가 은은히 비침)
  static const Color floatingBarFill = Color(0xf019191c);

  // 글자: 제목 > 읽는 설명 > 시각·묶음 이름 > 못 누르는 것 (읽는 글은 면 위 명암비 4.5 이상)
  static const Color textPrimary = Color(0xfff5f5f5);
  static const Color textSecondary = Color(0xffb8b8b8);
  static const Color textMeta = Color(0xff9e9e9e);
  static const Color textDisabled = Color(0xff5c5c5c);

  // 강조(흰색 단색)와 상태
  static const Color accent = Color(0xffffffff);
  static const Color onAccent = Color(0xff000000);
  static const Color danger = Color(0xffff5a5f);
  static const Color onDanger = Color(0xffffffff);
  static const Color scrim = Color(0x99000000);
  // 분석 차례를 기다리는 칸 덮개: 검정 45% (장면 형태는 보이게)
  static const Color waitingTileDim = Color(0x73000000);
  static const Color transparent = Color(0x00000000);

  // 선택 상태: 흰 글자 + 가는 고리 (꽉 찬 흰 타일 없음)
  static const Color selectionRing = Color(0xffffffff);
  static const Color selectionRingSoft = Color(0x66ffffff);

  // 스크러버 트랙
  static const Color trackInactive = Color(0x47ffffff);
  static const Color trackActive = Color(0xffffffff);
  // 눈금 표시: 선택 안 된 것은 흰색 55% / 40%, 선택된 것은 흰색 + glow
  static const Color markerDim = Color(0x8cffffff);
  static const Color dotDim = Color(0x66ffffff);
  // 필름 줄 (#313): 썸네일 읽기 전 칸, 타구 구간 띠 흰색 30%, 칸 경계선
  static const Color filmCellPlaceholder = Color(0xff262626);
  static const Color filmFlightBand = Color(0x4dffffff);
  static const Color filmCellDivider = Color(0x66000000);
  // 필름 위 스코어 표시 보이는 구간 띠·손잡이
  static const Color filmRange = Color(0xffffd60a);
  // 필름 위 자르기로 빠지는 구간을 덮는 어두운 막
  static const Color filmTrimScrim = Color(0xa6000000);

  // 편집 안내선 (정지 상태에서 곡선 전체를 얇게 표시)
  static const Color guideLine = Color(0x80ffffff);
  // 점 손잡이·안내선 어두운 외곽선 (밝은 영상 위 구분용)
  static const Color handleOutline = Color(0xa6000000);
  // 선택하지 않은 점·착지 손잡이: 흰색 60% (선택한 점은 흰색 초점 괄호)
  static const Color handleDim = Color(0x99ffffff);
  // 끊긴 비행을 이은 궤적의 착지 자리 원 (#177, 밝은 영상 위 구분용 어두운 외곽선 handleOutline)
  static const Color landingMarker = Color(0xffffffff);
  // 착지 손잡이 (#1057): 무광 검정 금속 (위 밝음 > 아래 어두움), 윗변 반사광
  static const Color knobTop = Color(0xff45454c);
  static const Color knobBottom = Color(0xff0b0b0d);
  static const Color knobRimLight = Color(0x8cffffff);
  static const Color knobRimDark = Color(0x1fffffff);
  static const Color knobShadow = Color(0x73000000);
  // 영상에 고정되는 표식 (타석·타깃): 흰 선 + 어두운 외곽선, 깃발·과녁·핀 빨강, 땅 그림자 검정 40%
  static const Color sceneMarkerStroke = Color(0xffffffff);
  static const Color sceneMarkerOutline = Color(0x8c000000);
  static const Color sceneMarkerAccent = Color(0xffff3b30);
  static const Color sceneMarkerShadow = Color(0x66000000);
  // 표식 라벨: 말풍선 바탕 검정 70%, 흰 글자
  static const Color sceneMarkerLabelFill = Color(0xb3000000);
  static const Color sceneMarkerLabelText = Color(0xffffffff);
  // 스코어 표시의 작은 이름·골프장·칸 이름, 칸 나눔선
  static const Color scorecardSecondaryText = Color(0xccffffff);
  static const Color scorecardDivider = Color(0x40ffffff);

  // 설정 PRO 카드 바탕
  static const Color proCard = Color(0xff0c1224);
  static const Color proCardClear = Color(0x000c1224);
  // PRO 표식 획: 선 팔레트의 민트 > 하늘 > 보라 > 분홍 > 노랑
  static const List<Color> proMarkStroke = <Color>[
    Color(0xff2ef2c0),
    Color(0xff4fd8ff),
    Color(0xffa259ff),
    Color(0xffff4fa3),
    Color(0xffffd84a),
  ];

  // 궤적 색 10개 (toTrajectoryPaletteNames와 같은 순서)
  static const List<Color> trajectoryPalette = <Color>[
    Color(0xffff3b30),
    Color(0xffffffff),
    Color(0xffffe600),
    Color(0xffff8a00),
    Color(0xffbbf777),
    Color(0xff2ef2c0),
    Color(0xff4fd8ff),
    Color(0xff2f6bff),
    Color(0xffa259ff),
    Color(0xffff4fa3),
  ];
  static List<String> toTrajectoryPaletteNames(AppLocalizations texts) =>
      <String>[
        texts.commonColorRed,
        texts.commonColorWhite,
        texts.commonColorYellow,
        texts.commonColorOrange,
        texts.commonColorLime,
        texts.commonColorMint,
        texts.commonColorSky,
        texts.commonColorBlue,
        texts.commonColorPurple,
        texts.commonColorPink,
      ];
}
