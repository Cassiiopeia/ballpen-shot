import 'dart:ui';

/// 색 토큰: 다크 고정 화면색, 유리 패널, 선택 상태, 궤적 팔레트
abstract final class BsColors {
  // 바탕 (녹색 기운의 검정)
  static const Color background = Color(0xff070b08);
  static const Color surface = Color(0xff101612);
  static const Color surfaceRaised = Color(0xff19211b);

  // 유리 패널 (영상 위 반투명)
  static const Color glassFill = Color(0x8c121814);
  static const Color glassBorder = Color(0x2effffff);
  // 유리 패널 안 타일 바탕
  static const Color tileFill = Color(0x14ffffff);

  // 글자
  static const Color textPrimary = Color(0xfff4f7f2);
  static const Color textSecondary = Color(0xffa4aea6);
  static const Color textDisabled = Color(0xff5c665e);

  // 강조와 상태
  static const Color accent = Color(0xffbbf777);
  static const Color onAccent = Color(0xff0d1a05);
  static const Color danger = Color(0xffff5a5f);
  static const Color onDanger = Color(0xffffffff);
  static const Color scrim = Color(0x99000000);
  static const Color transparent = Color(0x00000000);

  // 선택 상태 (밝은 바탕 + 어두운 글자)
  static const Color selectedFill = Color(0xf2ffffff);
  static const Color onSelected = Color(0xff0b100c);
  static const Color selectionRing = Color(0xffffffff);

  // 스크러버 트랙
  static const Color trackInactive = Color(0x47ffffff);
  static const Color trackActive = Color(0xffffffff);

  // 편집 안내선 (정지 상태에서 곡선 전체를 얇게 표시)
  static const Color guideLine = Color(0x80ffffff);
  // 점 손잡이·안내선 어두운 외곽선 (밝은 영상 위 구분용)
  static const Color handleOutline = Color(0xa6000000);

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
