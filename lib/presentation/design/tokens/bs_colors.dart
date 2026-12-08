import 'dart:ui';

/// 색 토큰: 순수 검정 바탕, 단색 면 2단계, 흰색 강조, 선택 고리, 궤적 팔레트, 편집 아래 유리 면, 필름 줄
abstract final class BsColors {
  // 바탕 (순수 검정) + 면 2단계 (단색)
  static const Color background = Color(0xff000000);
  static const Color surface = Color(0xff0d0d0d);
  static const Color surfaceRaised = Color(0xff161616);

  // 구분선: 흰색 9% (면 테두리, 목록 구분)
  static const Color separatorLine = Color(0x17ffffff);
  // 영상 위 조작부 바탕: 검정 55% (흰 기운 없음)
  static const Color videoOverlayFill = Color(0x8c000000);
  // 유리 면 위 가장자리 반사광: 흰색 18%
  static const Color glassEdgeHighlight = Color(0x2effffff);
  // 격자 위 떠 있는 작업 줄 바탕: 올린 면(#161616) 88% (뒤 격자가 은은히 비침)
  static const Color floatingBarFill = Color(0xe0161616);

  // 글자: 흰색 > 회색 > 어두운 회색
  static const Color textPrimary = Color(0xfff5f5f5);
  static const Color textSecondary = Color(0xff8a8a8a);
  static const Color textDisabled = Color(0xff555555);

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
  // 눈금자: 작은 눈금 35%, 큰 눈금 70%, 초 숫자는 어두운 회색
  static const Color rulerTick = Color(0x59ffffff);
  static const Color rulerTickMajor = Color(0xb3ffffff);
  static const Color rulerLabel = textDisabled;

  // 편집 안내선 (정지 상태에서 곡선 전체를 얇게 표시)
  static const Color guideLine = Color(0x80ffffff);
  // 점 손잡이·안내선 어두운 외곽선 (밝은 영상 위 구분용)
  static const Color handleOutline = Color(0xa6000000);
  // 선택하지 않은 점 손잡이 고리: 흰색 70% (선택한 점은 흰색 + 큰 고리 + glow)
  static const Color handleRingDim = Color(0xb3ffffff);
  // 끊긴 비행을 이은 궤적의 착지 자리 원 (#177, 밝은 영상 위 구분용 어두운 외곽선 handleOutline)
  static const Color landingMarker = Color(0xffffffff);
  // 영상에 고정되는 표식 (타석·타깃): 흰 선 + 어두운 외곽선, 깃발·과녁·핀 빨강, 땅 그림자 검정 40%
  static const Color sceneMarkerStroke = Color(0xffffffff);
  static const Color sceneMarkerOutline = Color(0x8c000000);
  static const Color sceneMarkerAccent = Color(0xffff3b30);
  static const Color sceneMarkerShadow = Color(0x66000000);
  // 표식 라벨: 말풍선 바탕 검정 70%, 흰 글자
  static const Color sceneMarkerLabelFill = Color(0xb3000000);
  static const Color sceneMarkerLabelText = Color(0xffffffff);

  // 궤적 색 10개 (trajectoryPaletteNames와 같은 순서)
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
  static const List<String> trajectoryPaletteNames = <String>[
    '빨강',
    '흰색',
    '노랑',
    '주황',
    '라임',
    '민트',
    '하늘',
    '파랑',
    '보라',
    '분홍',
  ];
}
